<#
.SYNOPSIS
  Turn NVIDIA NGX (DLSS) runtime logging on or off, the way NVIDIA's own DLSS SDK does it.

.DESCRIPTION
  WHY THIS EXISTS
    On the DGX Spark, DLSS 5 Neural Rendering (NR) loads under Linux/FEX but never reaches the
    pixels. Its input scan rejects every candidate, and nobody knows what the real integration
    passes (insertion point, input resources, DLSSNR.ScalingRatio). The RTX Spark runs official
    DLSS 5 integrations (War Thunder, NBA 2K27) on the same GPU family. NGX's own log is the
    cheapest way to see what they actually do, with no injection, so it is safe alongside
    anti-cheat.

  WHAT IT TOUCHES (all under HKLM\SOFTWARE\NVIDIA Corporation\Global\NGXCore, so admin is needed)
    LogLevel              DWORD  1 = on, 2 = verbose   (NVIDIA/DLSS utils/ngx_log_*.reg)
    ShowDlssIndicator     DWORD  0x400 = on-screen DLSS indicator for shipping game DLLs.
                                 NVIDIA's utils/ngx_driver_onscreenindicator.reg writes 1, which only
                                 covers developer DLSS builds: with 1 a game's DLSS 310.5.2 showed
                                 nothing (Skyrim, 2026-12-02). 1024 matches NVIDIA's driver guide
                                 (__NGX_SHOW_INDICATOR=1024).
  The previous values are saved to NgxLogging-backup.json beside this script and restored by -Off,
  so -Off leaves the key exactly as it was found (including "value absent").

.EXAMPLE
  .\Set-NgxLogging.ps1 -On -Verbose2 -Indicator     # before the test run
  .\Set-NgxLogging.ps1 -Off                         # afterwards: restores what was there
  .\Set-NgxLogging.ps1                              # show the current values only
#>
[CmdletBinding()]
param([switch]$On, [switch]$Off, [switch]$Verbose2, [switch]$Indicator)

$ErrorActionPreference = 'Stop'
$keyPath = 'SOFTWARE\NVIDIA Corporation\Global\NGXCore'
$names   = 'LogLevel', 'ShowDlssIndicator'
$backup  = Join-Path $PSScriptRoot 'NgxLogging-backup.json'

function Show-State {
    $k = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($keyPath)
    foreach ($n in $names) { '{0,-18} = {1}' -f $n, ($(if ($k) { $k.GetValue($n, '<absent>') } else { '<no key>' })) }
    if ($k) { $k.Close() }
}

if ($On -and $Off) { Write-Host 'Use -On or -Off, not both.'; exit 2 }
if (-not ($On -or $Off)) { Show-State; exit 0 }

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
         [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { Write-Host 'Needs an elevated PowerShell (the values live under HKLM).'; exit 2 }

$k = [Microsoft.Win32.Registry]::LocalMachine.CreateSubKey($keyPath)
try {
    if ($On) {
        if (-not (Test-Path $backup)) {     # never overwrite the ORIGINAL state with a later one
            $prev = @{}; foreach ($n in $names) { $prev[$n] = $k.GetValue($n, $null) }
            $prev | ConvertTo-Json | Set-Content -Encoding UTF8 $backup
        }
        $k.SetValue('LogLevel', $(if ($Verbose2) { 2 } else { 1 }), [Microsoft.Win32.RegistryValueKind]::DWord)
        if ($Indicator) { $k.SetValue('ShowDlssIndicator', 0x400,[Microsoft.Win32.RegistryValueKind]::DWord) }
    } else {
        if (-not (Test-Path $backup)) { Write-Host "No backup at $backup; nothing to restore."; exit 1 }
        $prev = Get-Content $backup -Raw | ConvertFrom-Json
        foreach ($n in $names) {
            $v = $prev.$n
            if ($null -eq $v) { $k.DeleteValue($n, $false) }
            else { $k.SetValue($n, [int]$v, [Microsoft.Win32.RegistryValueKind]::DWord) }
        }
        Remove-Item $backup
    }
} finally { $k.Close() }
Show-State   # read back what is actually there now
