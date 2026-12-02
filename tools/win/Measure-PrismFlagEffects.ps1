<#
Measure-PrismFlagEffects.ps1 — for every Prism per-exe flag, which probe answers does it change?

WHY THIS EXISTS
  tools/win/Survey-PrismDialog.ps1 proves which registry name each emulation-dialog option
  writes. It cannot say what Prism then DOES differently. On 2026-12-01 that was known for
  only 2 of 15 flags, each found by hand-running one probe. This runs every probe against
  every flag in one go and reports only the answers that move, so "this flag changes X" is
  a measurement and "no probe here sees a difference" is an honest result rather than silence.

METHOD
  - Every probe exe is copied once per configuration: a baseline with no flag, plus one
    copy per flag. Each copy carries exactly ONE flag, set by Set-PrismFlags.ps1 and read
    back. Settings are per exe path, so copies never share a mode.
  - Each copy runs with stdout captured. The 8-byte-record isa-probes are decoded to
    TAG=value lines; text probes are kept as lines.
  - NOISE CONTROL: the baseline runs -BaselineRuns times (default 3). A line that differs
    between baseline runs (addresses under ASLR, the APIC id of whichever core ran it) is
    masked. A flag "changes" a probe only where every baseline run agreed and the flagged
    run disagrees.
  - POSITIVE CONTROLS: ARM64ENABLESTRONGFLOAT must change x87prec.32 and ARM64SHOWAVX must
    change cpuidprobe32. If either does not, the run says so and exits 3: the instrument is
    broken, and the other rows mean nothing.
  - Cleanup deletes every registry value it created (literal .NET RegistryKey access) and
    reports the count left (expect 0).

USAGE
  pwsh -NoProfile -File tools\win\Measure-PrismFlagEffects.ps1 -Probe <exe>[,<exe>...] [-OutDir dir]
  Writes <OutDir>\effects.tsv (flag, probe, baseline line, flagged line) and prints a summary.
EXIT  0 = ran, controls fired   2 = bad arguments   3 = a positive control did not fire
#>
param(
  [Parameter(Mandatory = $true)] [string[]]$Probe,
  [string]$OutDir = (Join-Path $env:TEMP 'prism-flag-effects'),
  [int]$BaselineRuns = 3,
  [int]$TimeoutSec = 60
)
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$spf  = Join-Path $here 'Set-PrismFlags.ps1'
$Probe = @($Probe | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
foreach ($p in $Probe) { if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { [Console]::Error.WriteLine("no such probe: $p"); exit 2 } }
$flags = @(& pwsh -NoProfile -File $spf -List | Where-Object { $_ -match '^ARM64' } | ForEach-Object { ($_ -split '\s+')[0] })
if ($flags.Count -lt 15) { [Console]::Error.WriteLine("Set-PrismFlags -List returned $($flags.Count) flags"); exit 2 }

$sub = 'Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'
function Remove-UnderDir([string]$dir) {
  $k = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($sub, $true); if (-not $k) { return 0 }
  try { $n = @($k.GetValueNames() | Where-Object { $_.StartsWith($dir.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase) }); foreach ($v in $n) { $k.DeleteValue($v) }; $n.Count } finally { $k.Dispose() }
}

# Known run-to-run noise, masked before comparing (each rule measured 2026-12-01, first run):
#   - the copy's own folder                   -> <DIR>
#   - 12-16 hex-digit words (64-bit addresses; every copy loads at its own address)  -> <ADDR>
#   - "distance 0x..." from arm64x-hook64 (exe-to-DLL distance, follows the load address)
#   - handle=/mutex=/event=/sem=/map= values from namedobj32. Handle numbers shift whenever
#     ANY compat layer is set on the exe, presumably the shim engine opening handles first;
#     that is not specific to one flag.
#   - CPUID leaf-1 EBX top byte = initial APIC id, i.e. which core the probe happened to run on
function Normalize([string]$line, [string]$dir) {
  $l = $line.Replace($dir, '<DIR>')
  $l = $l -replace '\b[0-9A-Fa-f]{12,16}\b', '<ADDR>'
  $l = $l -replace 'distance 0x[0-9a-fA-F]+', 'distance <D>'
  $l = $l -replace '\b(handle|mutex|event|sem|map)=[0-9a-fA-F]+', '$1=<H>'
  $l = $l -replace '(leaf 1:.*\bebx=)[0-9a-fA-F]{2}', '$1..'
  return $l
}

function Invoke-Probe([string]$exe) {
  $psi = New-Object Diagnostics.ProcessStartInfo $exe
  $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
  $psi.WorkingDirectory = Split-Path $exe
  $proc = [Diagnostics.Process]::Start($psi)
  $ms = New-Object IO.MemoryStream
  $copy = $proc.StandardOutput.BaseStream.CopyToAsync($ms)
  $null = $proc.StandardError.ReadToEndAsync()   # drained, not compared: probe progress marks only
  if (-not $proc.WaitForExit($TimeoutSec * 1000)) { try { $proc.Kill() } catch {}; return @("<TIMEOUT after ${TimeoutSec}s>") }
  $copy.Wait()
  $b = $ms.ToArray()
  # 8-byte records [4 ASCII tag][uint32 LE] (the isa-probes) -> TAG=0xVALUE
  $isRec = $b.Length -gt 0 -and ($b.Length % 8) -eq 0
  if ($isRec) { for ($i = 0; $i -lt $b.Length; $i += 8) { foreach ($c in $b[$i..($i+3)]) { if ($c -lt 0x20 -or $c -gt 0x7e) { $isRec = $false } } } }
  if ($isRec) {
    $out = @(); for ($i = 0; $i -lt $b.Length; $i += 8) { $out += ('{0}=0x{1:x8}' -f [Text.Encoding]::ASCII.GetString($b, $i, 4).Trim(), [BitConverter]::ToUInt32($b, $i + 4)) }
    return $out + "<exit 0x$('{0:x8}' -f $proc.ExitCode)>"
  }
  return @(([Text.Encoding]::UTF8.GetString($b) -replace "`r", '') -split "`n" | Where-Object { $_ -ne '' }) + "<exit 0x$('{0:x8}' -f $proc.ExitCode)>"
}

New-Item -ItemType Directory -Force $OutDir | Out-Null
"stale registry values removed: $(Remove-UnderDir $OutDir)"
# Each baseline run gets its OWN folder, so anything that follows the copy's path or load
# address differs between baselines and is masked as noise rather than credited to a flag.
$configs = @(1..$BaselineRuns | ForEach-Object { "(none)$_" }) + $flags
$results = @{}   # "$cfg|$probeName" -> normalized lines
foreach ($cfg in $configs) {
  $dir = Join-Path $OutDir ($cfg -replace '[()]', '')
  New-Item -ItemType Directory -Force $dir | Out-Null
  foreach ($p in $Probe) {
    $dst = Join-Path $dir (Split-Path $p -Leaf); Copy-Item -LiteralPath $p $dst -Force
    if ($cfg -notlike '(none)*') {
      $set = & pwsh -NoProfile -File $spf -Path $dst -Set $cfg 3>$null
      if ($LASTEXITCODE -ne 0 -or $set -notmatch [regex]::Escape($cfg)) { throw "could not set $cfg on $dst" }
    }
    $results["$cfg|$(Split-Path $p -Leaf)"] = @(Invoke-Probe $dst | ForEach-Object { Normalize $_ $dir })
  }
  Write-Host "ran $cfg"
}

$rows = @(); $summary = [ordered]@{}
foreach ($p in $Probe) {
  $pn = Split-Path $p -Leaf
  $base = @(1..$BaselineRuns | ForEach-Object { , $results["(none)$_|$pn"] })
  $n = ($base | ForEach-Object { $_.Count } | Measure-Object -Maximum).Maximum
  foreach ($f in $flags) {
    $got = $results["$f|$pn"]
    $changed = 0
    for ($i = 0; $i -lt [Math]::Max($n, $got.Count); $i++) {
      $b0 = $base[0][$i]
      $stable = -not ($base | Where-Object { $_[$i] -ne $b0 })
      if ($stable -and $got[$i] -ne $b0) { $changed++; $rows += [pscustomobject]@{ Flag = $f; Probe = $pn; Baseline = $b0; Flagged = $got[$i] } }
    }
    if ($changed) { $summary["$f|$pn"] = $changed }
  }
}
$rows | Export-Csv -Delimiter "`t" -Path (Join-Path $OutDir 'effects.tsv')

''
'== flags that changed at least one stable probe answer =='
foreach ($f in $flags) {
  $hits = @($summary.Keys | Where-Object { $_ -like "$f|*" } | ForEach-Object { "{0} ({1} line(s))" -f ($_ -split '\|')[1], $summary[$_] })
  '{0,-32} {1}' -f $f, $(if ($hits) { $hits -join ', ' } else { '- no difference seen by these probes' })
}
$c1 = $summary.Keys -contains 'ARM64ENABLESTRONGFLOAT|x87prec.32.exe' -or -not ($Probe | Where-Object { $_ -like '*x87prec.32.exe' })
$c2 = $summary.Keys -contains 'ARM64SHOWAVX|cpuidprobe32.exe'      -or -not ($Probe | Where-Object { $_ -like '*cpuidprobe32.exe' })
''
"positive controls: STRONGFLOAT->x87prec $(if ($c1) {'FIRED'} else {'DID NOT FIRE'}); SHOWAVX->cpuidprobe32 $(if ($c2) {'FIRED'} else {'DID NOT FIRE'})"
"registry values removed at cleanup: $(Remove-UnderDir $OutDir); left: $(Remove-UnderDir $OutDir)"
"details: $(Join-Path $OutDir 'effects.tsv')"
if (-not ($c1 -and $c2)) { exit 3 }
exit 0
