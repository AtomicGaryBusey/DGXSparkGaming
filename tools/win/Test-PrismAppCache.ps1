<#
Test-PrismAppCache.ps1 — does "Disable application cache" (ARM64JITCACHEDISABLED) stop Prism
writing a translation cache for an exe? Needs an ELEVATED PowerShell.

WHY THIS EXISTS
  Prism caches translated code per module in C:\Windows\XtaCache (written by the XtaCache
  service), so the next launch skips translation. "Disable application cache" is documented to
  make the emulator recompile everything every run. That changes no instruction's answer, so
  tools/win/Measure-PrismFlagEffects.ps1 cannot see it. What it should change is whether cache
  files appear. XtaCache is readable only by administrators, which is why this is a separate
  script.

METHOD
  - Two fresh copies of one x86 probe, each under a NEW random name so Prism has never seen
    them: A with no flag, B with ARM64JITCACHEDISABLED, set via Set-PrismFlags.ps1 and read
    back.
  - Snapshot XtaCache (name, size, write time). Run A, wait for the service to settle,
    snapshot again; then the same for B.
  - Report the files each run created or changed. Prediction: A creates or updates cache
    files; B creates none.
  - Controls: A must produce at least one cache change, or the test proves nothing
    ("CONTROL DEAD"). Each probe must produce the same output.
  - Reads XtaCache only. Writes only the two copies, their HKCU flag values (removed at the
    end) and a report file.

USAGE (elevated):  pwsh -NoProfile -ExecutionPolicy Bypass -File tools\win\Test-PrismAppCache.ps1 -Probe <x86 exe> [-Report out.txt]
#>
param(
  [Parameter(Mandatory = $true)] [string]$Probe,
  [string]$Report = (Join-Path $env:TEMP 'prism-appcache-report.txt'),
  [int]$SettleSec = 30
)
# FIRST RUN (2026-12-01) WAS "CONTROL DEAD": the unflagged copy created no cache files either.
# Most likely cause: the cache is keyed by module CONTENT, and both copies were byte-identical to
# a probe already run dozens of times, so its cache already existed. Each copy is therefore made
# UNIQUE: the PE TimeDateStamp is randomised and random bytes are appended as an overlay. Neither
# changes what the code does. Use a probe with deterministic output (e.g. a3store.32.exe):
# cpuidprobe32 prints the APIC id of whatever core it ran on.
function New-UniqueCopy([string]$src, [string]$dst) {
  $b = [IO.File]::ReadAllBytes($src)
  $pe = [BitConverter]::ToInt32($b, 0x3C)
  $rng = [Security.Cryptography.RandomNumberGenerator]::Create(); $rnd = New-Object byte[] 4; $rng.GetBytes($rnd)
  [Array]::Copy($rnd, 0, $b, $pe + 8, 4)                       # IMAGE_FILE_HEADER.TimeDateStamp
  $tail = New-Object byte[] 4096; $rng.GetBytes($tail)
  [IO.File]::WriteAllBytes($dst, [byte[]]($b + $tail))
}
$ErrorActionPreference = 'Stop'
$cache = Join-Path $env:SystemRoot 'XtaCache'
$spf = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'Set-PrismFlags.ps1'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Write-Host 'Needs an elevated PowerShell (XtaCache is admin-only).'; exit 2 }
if (-not (Test-Path -LiteralPath $Probe -PathType Leaf)) { Write-Host "no such probe: $Probe"; exit 2 }

$out = New-Object Collections.Generic.List[string]
function Say([string]$s) { Write-Host $s; $out.Add($s) }
function Snap { $h = @{}; Get-ChildItem -LiteralPath $cache -Recurse -File -Force -ErrorAction SilentlyContinue | ForEach-Object { $h[$_.FullName] = "$($_.Length)|$($_.LastWriteTimeUtc.Ticks)" }; $h }
function Diff($before, $after) { @($after.Keys | Where-Object { $before[$_] -ne $after[$_] } | Sort-Object) }
function Run([string]$exe) { $p = Start-Process -FilePath $exe -NoNewWindow -PassThru -Wait -RedirectStandardOutput "$exe.out"; Get-Content "$exe.out" -Raw }

$work = Join-Path $env:TEMP ("prism-appcache-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory $work | Out-Null
$tag = [guid]::NewGuid().ToString('N').Substring(0, 10)
$A = Join-Path $work "cacheA_$tag.exe"; $B = Join-Path $work "cacheB_$tag.exe"
New-UniqueCopy $Probe $A; New-UniqueCopy $Probe $B
Say ("copies unique: A sha256 {0}…  B sha256 {1}…" -f (Get-FileHash $A).Hash.Substring(0, 12), (Get-FileHash $B).Hash.Substring(0, 12))
Say "XtaCache service: $((Get-Service XtaCache).Status)   probe: $Probe"
Say ("flag on B: " + (& pwsh -NoProfile -File $spf -Path $B -Set ARM64JITCACHEDISABLED 3>$null))
Say ("flag on A: " + (& pwsh -NoProfile -File $spf -Path $A))

$s0 = Snap; Say "XtaCache files before: $($s0.Count)"
function Newest { $f = Get-ChildItem -LiteralPath $cache -Recurse -File -Force -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1; if ($f) { "$($f.LastWriteTime.ToString('HH:mm:ss')) $($f.Name)" } else { 'none' } }
Say "newest cache file before: $(Newest)   (now $(Get-Date -Format HH:mm:ss))"
$oa = Run $A; Start-Sleep -Seconds $SettleSec; $s1 = Snap; $da = Diff $s0 $s1
Say "A (no flag)          : $($da.Count) cache file(s) created/changed"; $da | Select-Object -First 10 | ForEach-Object { Say "    $_" }
$ob = Run $B; Start-Sleep -Seconds $SettleSec; $s2 = Snap; $db = Diff $s1 $s2
Say "B (JITCACHEDISABLED) : $($db.Count) cache file(s) created/changed"; $db | Select-Object -First 10 | ForEach-Object { Say "    $_" }
Say "newest cache file after both runs: $(Newest)"
Say ("probe outputs identical: " + ($oa -eq $ob) + "   (only meaningful for a probe with deterministic output)")
if ($da.Count -eq 0) { Say 'CONTROL DEAD: the unflagged run created no cache files, so this run cannot judge the flag.'; $verdict = 'NO VERDICT' }
elseif ($db.Count -eq 0) { $verdict = 'FLAG WORKS: cache written without it, none with it' }
else { $verdict = 'FLAG NOT SEEN: cache files appeared with the flag set as well' }
Say "RESULT: $verdict"

& pwsh -NoProfile -File $spf -Path "$A,$B" -Clear | Out-Null   # one comma string: pwsh -File does not pass arrays
Remove-Item -Recurse -Force $work
$out | Set-Content -LiteralPath $Report -Encoding utf8
Write-Host "report written: $Report"
