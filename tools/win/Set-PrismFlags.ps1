<#
Set-PrismFlags.ps1 — read, set and clear Prism's per-executable emulation settings from a
script, instead of Properties -> Compatibility -> Windows on Arm -> Change emulation settings.

WHY THIS EXISTS
  On RTX Spark the x86 translator is Microsoft's Prism, and its per-exe settings are this
  platform's equivalent of running FEX and Box64 side by side: a second implementation to A/B
  against. On 2026-12-01 every A/B needed AGB to click through a dialog for each copy of each
  probe, and the only proof of which mode a run used was a registry read done afterwards. That
  does not scale to a probe suite, let alone a game library, and a mode you cannot prove you
  were in is an adjective.

WHERE THE SETTINGS LIVE (measured on Windows 11 26H1, build 28000.3620)
  HKCU\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers
    value name = the exe's full path, data = "~ FLAG FLAG ..."
  (HKLM, same path, for all users.) The value is shared with ordinary compatibility layers
  such as RUNASADMIN or WIN7RTM, so this script only ever adds or removes ARM64* tokens and
  preserves everything else it finds.

WHERE THE FLAG NAMES COME FROM
  Not from documentation: Microsoft documents what each setting does but not its registry
  name. The 15 names below are the complete set of ARM64* strings in
  C:\Windows\System32\acppage.dll, the Compatibility property page that writes them
  (UTF-16 string scan, 2026-12-01). The meaning of each is matched to Microsoft Learn's
  "Adjust emulation settings on Arm". Two are VERIFIED end to end (2026-12-01):
    - the dialog writes that exact name (registry read back), AND
    - this script, with no dialog involved, writes it in the dialog's exact "~ FLAG" format,
      AND Prism honours it: ARM64ENABLESTRONGFLOAT turns x87prec.32's 64-bit-mantissa
      failures into SDM-exact passes; ARM64SHOWAVX makes a 32-bit cpuidprobe report
      XSAVE/OSXSAVE/AVX/AVX2. No restart or cache flush was needed: the next launch
      picked up the change.
  The rest are INFERRED from their names and are labelled so in -List output. Do not cite an
  inferred meaning as fact; verify it the same way first: dialog read-back plus a probe
  whose answer moves. A new Windows build can add or rename flags: re-scan acppage.dll after
  an OS update.

USAGE
  .\Set-PrismFlags.ps1 -List                              # known flags, meanings, verified?
  .\Set-PrismFlags.ps1 -Path game.exe                     # show current flags
  .\Set-PrismFlags.ps1 -Path game.exe -Add ARM64ENABLESTRONGFLOAT
  .\Set-PrismFlags.ps1 -Path game.exe -Remove ARM64ENABLESTRONGFLOAT
  .\Set-PrismFlags.ps1 -Path game.exe -Set ARM64SHOWAVX   # exactly these ARM64 flags
  .\Set-PrismFlags.ps1 -Path game.exe -Clear              # remove all ARM64 flags
  .\Set-PrismFlags.ps1 -Path *.exe -Show                  # several at once (wildcards)
  -AllUsers writes HKLM instead of HKCU (needs an elevated shell). -WhatIf previews.
  Unknown flag names are refused unless -Force, so a typo cannot silently do nothing.
  Flags may be comma-separated even under `pwsh -File` (which passes "A,B" as one string).
  Paths are NOT split on commas, since a Windows filename may contain one: use a wildcard
  or one call per path.
TESTED 2026-12-01 on the RTX Spark, 14 cases on throwaway copies: show, add, idempotent add,
  second flag, remove, set, clear (value deleted), unknown flag refused (exit 2, nothing
  written), non-ARM64 name refused, -WhatIf writes nothing, missing file refused, an
  unrelated WIN7RTM layer preserved through add and clear, wildcard set.

OUTPUT / EXIT
  One line per exe: "<path><TAB><flags>" after the change, read back from the registry.
  Exit 0 = every read-back matches what was asked; 1 = a read-back mismatch;
  2 = bad arguments (unknown flag, missing file).

THE ONE THING THIS DOES NOT PROVE
  That Prism HONOURED the flag. The registry is the request; the effect is a measurement.
  Pair a change with a probe whose answer moves with the setting (cpuidprobe32 for SHOWAVX,
  x87prec.32 for ENABLESTRONGFLOAT) before trusting it.

PWSH GOTCHA (cost one failed SSH setup on 2026-12-01)
  pwsh 7.7 defaults to $PSNativeCommandArgumentPassing = 'Windows', under which an "empty"
  native argument written as '""' is passed as the literal two characters "". ssh-keygen
  -N '""' therefore set a two-character passphrase. Pass '' with 'Standard' instead.
#>
[CmdletBinding(SupportsShouldProcess = $true, DefaultParameterSetName = 'Show')]
param(
  [Parameter(ParameterSetName = 'List', Mandatory = $true)] [switch]$List,
  [Parameter(ParameterSetName = 'Show',   Mandatory = $true, Position = 0)]
  [Parameter(ParameterSetName = 'Add',    Mandatory = $true, Position = 0)]
  [Parameter(ParameterSetName = 'Remove', Mandatory = $true, Position = 0)]
  [Parameter(ParameterSetName = 'Set',    Mandatory = $true, Position = 0)]
  [Parameter(ParameterSetName = 'Clear',  Mandatory = $true, Position = 0)]
  [string[]]$Path,
  [Parameter(ParameterSetName = 'Show')]   [switch]$Show,
  [Parameter(ParameterSetName = 'Add',    Mandatory = $true)] [string[]]$Add,
  [Parameter(ParameterSetName = 'Remove', Mandatory = $true)] [string[]]$Remove,
  [Parameter(ParameterSetName = 'Set',    Mandatory = $true)] [AllowEmptyCollection()] [string[]]$Set,
  [Parameter(ParameterSetName = 'Clear',  Mandatory = $true)] [switch]$Clear,
  [switch]$AllUsers,
  [switch]$Force
)
$ErrorActionPreference = 'Stop'

# name -> @(meaning, status). Status: VERIFIED = dialog set + registry read back on RTX Spark.
$Known = [ordered]@{
  # VERIFIED = (1) the dialog writes exactly this name, and (2) setting it with THIS script
  # changes a probe's answer the way Microsoft documents (evidence/2026-12-01-rtx-spark-day1/).
  'ARM64ENABLESTRONGFLOAT'         = @('Disable floating point optimization (x87 80-bit instead of 64-bit approximation)', 'VERIFIED: x87prec')
  'ARM64SHOWAVX'                   = @('Show newer emulated CPU features (32-bit x86 apps: AVX/AVX2/BMI/FMA/F16C)', 'VERIFIED: cpuidprobe32')
  'ARM64HIDEAVX'                   = @('Hide newer emulated CPU features (x64 apps)', 'inferred')
  'ARM64FORCEX86ONLY'              = @('Hide x64 emulation capability (x86 apps see no x64)', 'inferred')
  'ARM64JITCACHEDISABLED'          = @('Disable application cache', 'inferred')
  'ARM64CHPEDISABLED'              = @('Disable hybrid execution mode (CHPE, x86 apps only)', 'inferred')
  'ARM64MISCLIGHTWEIGHTFIXES'      = @('Additional lightweight emulation protections (ignore volatile metadata)', 'inferred')
  'ARM64INTERNALSELFMODRESTRICTED' = @('Strict self-modifying code support OR disable RWX page optimization (one of the two)', 'AMBIGUOUS')
  'ARM64FASTSELFMODDISABLED'       = @('Strict self-modifying code support OR disable RWX page optimization (the other one)', 'AMBIGUOUS')
  'ARM64BARRIERSX87_SIMD_ATOMIC'   = @('Multi-core memory ordering: barriers on x87/SIMD/atomics (a stricter level)', 'inferred')
  'ARM64BARRIERSSTRINGSTORES'      = @('Multi-core memory ordering: barriers on string stores (a stricter level)', 'inferred')
  'ARM64SINGLECORESPECIFIC'        = @('Multi-core memory ordering: force single core', 'inferred')
  'ARM64SAFEEMULATION'             = @('Preset: Safe', 'inferred')
  'ARM64STRICTEXECUTION'           = @('Preset: Strict', 'inferred')
  'ARM64VERYSTRICTEXECUTION'       = @('Preset: Very strict', 'inferred')
}

if ($List) {
  foreach ($k in $Known.Keys) { "{0,-32} {1,-20} {2}" -f $k, $Known[$k][1], $Known[$k][0] }
  exit 0
}

$hive = if ($AllUsers) { 'HKLM:' } else { 'HKCU:' }
$key  = "$hive\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers"

# Refusals go to stderr and exit 2. Not Write-Error: under $ErrorActionPreference='Stop' it
# terminates first, and the script would exit 1, which means "read-back mismatch" here.
function Stop-Usage([string]$msg) { [Console]::Error.WriteLine("Set-PrismFlags: $msg"); exit 2 }

# `pwsh -File x.ps1 -Set A,B` passes 'A,B' as ONE string (only the -Command path parses
# arrays), so split on commas here and accept both spellings.
function Split-Flags([string[]]$v) { @($v | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().ToUpperInvariant() } | Where-Object { $_ }) }
if ($Add)    { $Add    = Split-Flags $Add }
if ($Remove) { $Remove = Split-Flags $Remove }
if ($Set)    { $Set    = Split-Flags $Set }

function Test-Flags([string[]]$names) {
  foreach ($n in $names) {
    if ($n -notmatch '^ARM64[A-Z0-9_]+$') { Stop-Usage "not a Prism flag name: '$n' (they all start ARM64)" }
    if (-not $Known.Contains($n) -and -not $Force) {
      Stop-Usage "unknown flag '$n' -- not among the 15 in acppage.dll on build 28000. -List shows them; -Force to write it anyway."
    }
  }
}
# (Loop variable is NOT $set: PowerShell names are case-insensitive, so it would overwrite -Set.)
foreach ($grp in @($Add, $Remove, $Set)) { if ($grp) { Test-Flags $grp } }

# Expand wildcards; every target must be an existing file, recorded by its full path,
# because that full path IS the registry value name.
$targets = @()
foreach ($p in $Path) {
  $hits = @(Get-Item -Path $p -ErrorAction SilentlyContinue | Where-Object { -not $_.PSIsContainer })
  if (-not $hits) { Stop-Usage "no such file: $p" }
  $targets += $hits.FullName
}

function Get-Tokens([string]$exe) {
  $v = (Get-ItemProperty -Path $key -Name $exe -ErrorAction SilentlyContinue).$exe
  if ($null -eq $v) { return @{ Prefix = '~'; Tokens = @() } }
  $parts = @($v.Trim() -split '\s+' | Where-Object { $_ })
  $prefix = if ($parts.Count -and $parts[0] -eq '~') { '~' } else { '' }
  return @{ Prefix = $prefix; Tokens = @($parts | Where-Object { $_ -ne '~' }) }
}

$bad = 0
foreach ($exe in $targets) {
  $cur = Get-Tokens $exe
  $other = @($cur.Tokens | Where-Object { $_ -notlike 'ARM64*' })      # never touched
  $arm   = @($cur.Tokens | Where-Object { $_ -like 'ARM64*' })
  $want  = switch ($PSCmdlet.ParameterSetName) {
    'Add'    { @($arm + ($Add | ForEach-Object { $_.ToUpperInvariant() })) | Select-Object -Unique }
    'Remove' { $r = $Remove | ForEach-Object { $_.ToUpperInvariant() }; @($arm | Where-Object { $_ -notin $r }) }
    'Set'    { @($Set | ForEach-Object { $_.ToUpperInvariant() }) | Select-Object -Unique }
    'Clear'  { @() }
    default  { $arm }
  }
  $want = @($want)

  if ($PSCmdlet.ParameterSetName -ne 'Show') {
    $tokens = @($other + $want)
    $changed = (($arm -join ' ') -ne ($want -join ' '))
    if ($changed -and $PSCmdlet.ShouldProcess($exe, "Prism flags: [$($arm -join ' ')] -> [$($want -join ' ')]")) {
      if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
      if ($tokens.Count -eq 0) {
        Remove-ItemProperty -Path $key -Name $exe -ErrorAction SilentlyContinue
      } else {
        $prefix = if ($cur.Prefix) { $cur.Prefix } else { '~' }
        Set-ItemProperty -Path $key -Name $exe -Value (($prefix + ' ' + ($tokens -join ' ')).Trim()) -Type String
      }
    }
    # Read back from the registry rather than trusting the write.
    $after = @((Get-Tokens $exe).Tokens | Where-Object { $_ -like 'ARM64*' })
    if (-not $WhatIfPreference -and (($after -join ' ') -ne ($want -join ' '))) {
      Write-Warning "read-back mismatch for ${exe}: wanted [$($want -join ' ')], registry has [$($after -join ' ')]"
      $bad++
    }
    $arm = $after
  }
  $shown = if ($arm.Count) { $arm -join ' ' } else { '(none: Prism defaults)' }
  if ($other.Count) { $shown += "   [other layers kept: $($other -join ' ')]" }
  "{0}`t{1}" -f $exe, $shown
}
if ($bad) { exit 1 }
exit 0
