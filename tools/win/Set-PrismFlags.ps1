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

WHERE THE FLAG NAMES COME FROM, AND HOW EACH MEANING IS KNOWN
  Microsoft documents what each setting does but not its registry name.
  - Names: the 15 ARM64* strings in C:\Windows\System32\acppage.dll, the Compatibility page
    (UTF-16 string scan, 2026-12-01). That is the complete set on build 28000.
  - Meanings, ALL 15 CONFIRMED: tools/win/Survey-PrismDialog.ps1 drove the real dialog on
    throwaway x86 and x64 copies, set exactly one option per round, applied it, and read the
    registry back. Each option writes exactly one name, and each name is written by exactly
    one option. The two names an earlier version marked ambiguous are
    INTERNALSELFMODRESTRICTED = "Strict self-modifying code support" and
    FASTSELFMODDISABLED = "Disable RWX page performance optimization". The dialog greys out
    FORCEX86ONLY, SHOWAVX and CHPEDISABLED for x64 exes, and HIDEAVX for x86 exes; this script
    warns if you write one anyway.
  - Effect: 10 of the 15 are also proven to change Prism's behaviour when written by THIS
    script, with no dialog involved, on the next launch with no cache flush. The measurements
    are tools/win/Measure-PrismFlagEffects.ps1 runs, summarised per flag in
    evidence/2026-12-01-rtx-spark-day1/flag-matrix/README.md; -List shows the probe for each.
    The other 5 (JITCACHEDISABLED, MISCLIGHTWEIGHTFIXES, FASTSELFMODDISABLED and both BARRIERS
    levels) are proven to be what the dialog writes, but no probe here has yet seen them change
    anything. "Not seen" is not "does nothing".
  A new Windows build can add or rename flags: re-run Survey-PrismDialog.ps1 after an OS update.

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
  Paths may be too: -Path a.exe,b.exe. A path that names an existing file is always taken
  literally, so a filename that really contains a comma (or [ ]) still works.
TESTED 2026-12-01 on the RTX Spark, 25 cases on throwaway copies:
  - basics: show, add, idempotent add, second flag, remove, set, clear (value deleted)
  - refusals: unknown flag (exit 2, nothing written), non-ARM64 name, missing file, a comma
    list with one missing file (nothing written)
  - -WhatIf writes nothing
  - an unrelated WIN7RTM layer preserved through add and clear
  - paths: wildcard set, comma list, a real comma in a filename, [ ] in a filename, and a
    decoy whose path matches [v1.2] as a wildcard keeping its own flag through a -Clear of
    the bracketed exe
  - a duplicate path written and shown once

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

# name -> @(exact dialog label, applies-to, status)
#   applies-to: x86 / x64 / both, from whether the dialog enables the option for that exe type.
#   status:     dialog = the real dialog writes exactly this name for exactly this option
#                        (tools/win/Survey-PrismDialog.ps1, build 28000.3620, 2026-12-01;
#                        evidence/2026-12-01-rtx-spark-day1/prism-dialog-survey.tsv)
#               EFFECT = dialog-confirmed AND, set by this script, moves a probe's answer the
#                        way Microsoft documents (evidence/2026-12-01-rtx-spark-day1/kit2/)
#   Effects: evidence/2026-12-01-rtx-spark-day1/flag-matrix/README.md (Measure-PrismFlagEffects.ps1).
$Known = [ordered]@{
  'ARM64FORCEX86ONLY'              = @('Hide x64 emulation capability', 'x86', 'EFFECT: CPUID LM, NativeSysInfo')
  'ARM64SHOWAVX'                   = @('Show newer emulated CPU features', 'x86', 'EFFECT: cpuidprobe32')
  'ARM64HIDEAVX'                   = @('Hide newer emulated CPU features', 'x64', 'EFFECT: cpuidprobe64')
  'ARM64JITCACHEDISABLED'          = @('Disable application cache', 'both', 'dialog')
  'ARM64CHPEDISABLED'              = @('Disable hybrid execution mode', 'x86', 'EFFECT: prism-env32 CHPE')
  'ARM64MISCLIGHTWEIGHTFIXES'      = @('Additional lightweight emulation protections', 'both', 'dialog')
  'ARM64INTERNALSELFMODRESTRICTED' = @('Strict self-modifying code support', 'both', 'EFFECT: prism-smc64 D')
  'ARM64FASTSELFMODDISABLED'       = @('Disable RWX page performance optimization', 'both', 'dialog')
  'ARM64ENABLESTRONGFLOAT'         = @('Disable floating point optimization (x87 80-bit)', 'both', 'EFFECT: x87prec, x87sw')
  'ARM64SAFEEMULATION'             = @('Emulation settings group: Safe emulation', 'both', 'EFFECT: = CHPE off')
  'ARM64STRICTEXECUTION'           = @('Emulation settings group: Strict execution', 'both', 'EFFECT: CHPE off + SMC')
  'ARM64VERYSTRICTEXECUTION'       = @('Emulation settings group: Very strict execution', 'both', 'EFFECT: CHPE off + SMC')
  'ARM64BARRIERSX87_SIMD_ATOMIC'   = @('Multi-core settings: Strict multi-core operation', 'both', 'dialog')
  'ARM64BARRIERSSTRINGSTORES'      = @('Multi-core settings: Very strict multi-core operation', 'both', 'dialog')
  'ARM64SINGLECORESPECIFIC'        = @('Multi-core settings: Force single-core operation', 'both', 'EFFECT: prism-env 1 CPU')
}

if ($List) {
  "{0,-32} {1,-5} {2,-34} {3}" -f 'FLAG', 'FOR', 'CONFIRMED BY', 'DIALOG OPTION'
  foreach ($k in $Known.Keys) { "{0,-32} {1,-5} {2,-34} {3}" -f $k, $Known[$k][1], $Known[$k][2], $Known[$k][0] }
  ''
  'The dialog itself writes nothing for "Default" group, "Fast" multi-core, or "Use advanced settings"'
  'alone: those are the defaults. dialog = name<->option proven; EFFECT = also proven to change behaviour.'
  exit 0
}

# PE machine of an exe: 'x86', 'x64', or $null (not a PE / unreadable). Used only to WARN
# when a flag the dialog greys out for that architecture is written anyway.
function Get-PeArch([string]$f) {
  try {
    $fs = [IO.File]::OpenRead($f)
    try {
      $br = New-Object IO.BinaryReader($fs)
      if ($br.ReadUInt16() -ne 0x5A4D) { return $null }
      $fs.Position = 0x3C; $pe = $br.ReadInt32()
      if ($pe -lt 0 -or $pe + 6 -gt $fs.Length) { return $null }
      $fs.Position = $pe
      if ($br.ReadUInt32() -ne 0x00004550) { return $null }
      switch ($br.ReadUInt16()) { 0x014C { 'x86' } 0x8664 { 'x64' } default { $null } }
    } finally { $fs.Dispose() }
  } catch { return $null }
}

# Registry access goes through .NET RegistryKey, NOT Get-/Set-/Remove-ItemProperty: those treat
# -Name as a WILDCARD pattern, and these value names are file paths. Measured 2026-12-01: for
# "Game [v1.2].exe" the write landed but the read-back missed it, and -Clear could have deleted
# the flags of a DIFFERENT exe whose path matched the [v1.2] character class.
$subkey = 'Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'
$root   = if ($AllUsers) { [Microsoft.Win32.Registry]::LocalMachine } else { [Microsoft.Win32.Registry]::CurrentUser }
function Read-Layer([string]$name) {
  $k = $root.OpenSubKey($subkey, $false); if (-not $k) { return $null }
  try { return $k.GetValue($name, $null) } finally { $k.Dispose() }
}
function Write-Layer([string]$name, [string]$data) {    # $null/'' deletes the value
  $k = $root.CreateSubKey($subkey, $true)
  try {
    if ([string]::IsNullOrEmpty($data)) { $k.DeleteValue($name, $false) }
    else { $k.SetValue($name, $data, [Microsoft.Win32.RegistryValueKind]::String) }
  } finally { $k.Dispose() }
}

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

# Resolve targets. Every one must be an existing file, recorded by its full path, because that
# full path IS the registry value name. In order:
#   1. An argument naming an existing file is taken LITERALLY. That covers a filename containing
#      a comma, and one containing [ ] (wildcard syntax to -Path, so "Game [v1.2].exe" used to fail).
#   2. Otherwise, an argument containing commas is a list: `pwsh -File` passes "-Path a.exe,b.exe"
#      as ONE string, so split it and resolve each piece.
#   3. Otherwise it is a path or wildcard pattern.
# Duplicates (e.g. a file named twice, or by a pattern and by name) are written once.
function Resolve-One([string]$p) {
  if (Test-Path -LiteralPath $p -PathType Leaf) { return @((Get-Item -LiteralPath $p).FullName) }
  $hits = @(Get-Item -Path $p -ErrorAction SilentlyContinue | Where-Object { -not $_.PSIsContainer })
  if (-not $hits) {
    # A pattern like "C:\kits\run [2]\*-fp80.exe": the [2] in the FOLDER is literal, not a
    # character class. Retry with the folder escaped and only the leaf treated as a wildcard.
    $dir = Split-Path -Parent $p; $leaf = Split-Path -Leaf $p
    if ($dir) {
      $hits = @(Get-ChildItem -LiteralPath $dir -File -Filter $leaf -ErrorAction SilentlyContinue)
    }
  }
  if (-not $hits) { Stop-Usage "no such file: $p" }
  return @($hits.FullName)
}
$targets = @()
foreach ($p in $Path) {
  if (-not (Test-Path -LiteralPath $p -PathType Leaf) -and $p.Contains(',')) {
    foreach ($q in ($p -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })) { $targets += Resolve-One $q }
  } else {
    $targets += Resolve-One $p
  }
}
$targets = @($targets | Select-Object -Unique)

function Get-Tokens([string]$exe) {
  $v = Read-Layer $exe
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
    # Warn (do not refuse) when the dialog would grey the option out for this exe's arch.
    $peArch = Get-PeArch $exe
    foreach ($f in $want) {
      if ($Known.Contains($f) -and $peArch -and $Known[$f][1] -ne 'both' -and $Known[$f][1] -ne $peArch) {
        Write-Warning "$f is a $($Known[$f][1])-only option in the dialog, but $exe is $peArch; Prism probably ignores it."
      }
    }
    $tokens = @($other + $want)
    $changed = (($arm -join ' ') -ne ($want -join ' '))
    if ($changed -and $PSCmdlet.ShouldProcess($exe, "Prism flags: [$($arm -join ' ')] -> [$($want -join ' ')]")) {
      if ($tokens.Count -eq 0) {
        Write-Layer $exe $null
      } else {
        $prefix = if ($cur.Prefix) { $cur.Prefix } else { '~' }
        Write-Layer $exe (($prefix + ' ' + ($tokens -join ' ')).Trim())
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
