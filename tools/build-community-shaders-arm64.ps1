<#
.SYNOPSIS
  Builds Community Shaders (Skyrim SE) with the Windows-on-Arm hook fix, from source.

.DESCRIPTION
  WHY THIS EXISTS. Community Shaders 2.0.1 as shipped crashes on every launch on an RTX Spark
  (Windows on Arm, Prism) 5.6 s in, with EXCEPTION_ILLEGAL_INSTRUCTION at a `jmp` inside
  d3d11.dll. Its `stl::detour_vfunc` reads a D3D11/DXGI method's address from the object's vtable
  and inline-patches it with Detours. On ARM64, d3d11.dll and dxgi.dll are ARM64X images whose
  vtable slots point straight at ARM64EC (native) code, so the x64 `jmp` lands on ARM64
  instructions. Proof: evidence/2026-12-02-skyrimse-cs-arm64ec-crash/.

  The fix (tools/patches/community-shaders-2.0.1-arm64-vfunc-hooks.patch, GPL-3.0 like CS):
  on an ARM64 host, detour_vfunc skips Detours and calls CS's own Util::VTableHookFallback,
  which swaps the slot pointer. That chains exactly as the Detours chain did. x64 PCs are unchanged.

  This builds the DLL only. The shaders, features and other data come from the Nexus package,
  installed through Vortex as usual. Replace only SKSE\Plugins\CommunityShaders.dll and .pdb.

  Needs (all installed 2026-12-02 via winget, see docs/rtx/TOOLING.md):
    - Visual Studio 2026 Build Tools: VCTools workload, VC.Tools.x86.x64, Windows11SDK.26100.
      On ARM64 this gives a NATIVE arm64-hosted cl.exe that targets x64 (bin\Hostarm64\x64).
    - CMake >= 4.2 (Kitware.CMake, ARM64 build)
    - git with core.longpaths true (CS submodules exceed MAX_PATH)
  No admin rights needed for the script itself.

  Traps it handles:
    - There is no ARM64-TARGET compiler in that component set, so vcpkg's default host triplet
      (arm64-windows) cannot build. The host triplet is forced to the x64 overlay triplet.
    - vcpkg needs a FULL clone: the manifest's builtin-baseline is a commit hash.
    - vswhere.exe "not recognized" during the build is noise from a dev-shell helper; harmless.

.PARAMETER Commit
  CS commit to build. Default b4ad52aa3 is the "chore(release): 2.0.1" commit, matching the
  "hash: b4ad52aa3" line the Nexus DLL writes to CommunityShaders.log.

.EXAMPLE
  .\tools\build-community-shaders-arm64.ps1
  # -> %USERPROFILE%\src\cs\build\ALL\Release\CommunityShaders.dll
#>
[CmdletBinding()]
param(
    [string]$Commit = 'b4ad52aa3466d55eed0232939710411fe09e87fa',
    [string]$WorkDir = "$env:USERPROFILE\src",
    [string]$VsPath = 'C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools'
)
$ErrorActionPreference = 'Stop'
$patch = Join-Path $PSScriptRoot 'patches\community-shaders-2.0.1-arm64-vfunc-hooks.patch'
$cs = Join-Path $WorkDir 'cs'
$vcpkg = Join-Path $WorkDir 'vcpkg'
New-Item -ItemType Directory -Force $WorkDir | Out-Null

function Invoke-Native { param([scriptblock]$Cmd) & $Cmd; if ($LASTEXITCODE) { throw "failed ($LASTEXITCODE): $Cmd" } }

if (-not (Test-Path "$VsPath\Common7\Tools\Microsoft.VisualStudio.DevShell.dll")) { throw "VS Build Tools not found at $VsPath" }
Invoke-Native { git config --global core.longpaths true }

# --- source at the pinned commit, with submodules
if (-not (Test-Path $cs)) { Invoke-Native { git clone --filter=blob:none --no-checkout https://github.com/doodlum/skyrim-community-shaders.git $cs } }
Push-Location $cs
try {
    Invoke-Native { git fetch --quiet origin $Commit }
    Invoke-Native { git checkout --quiet --force $Commit }
    Invoke-Native { git submodule update --init --recursive --depth 1 }

    # --- the patch, idempotently: already applied if it reverse-applies cleanly
    git apply --reverse --check $patch 2>$null
    if ($LASTEXITCODE -eq 0) { Write-Host 'patch: already applied' }
    else { Invoke-Native { git apply $patch }; Write-Host 'patch: applied' }
} finally { Pop-Location }

# --- vcpkg (full clone: the manifest pins a baseline commit)
if (-not (Test-Path $vcpkg)) { Invoke-Native { git clone https://github.com/microsoft/vcpkg.git $vcpkg } }
if (-not (Test-Path "$vcpkg\vcpkg.exe")) { Invoke-Native { & "$vcpkg\bootstrap-vcpkg.bat" -disableMetrics } }

# --- VS dev environment: arm64 host, x64 target
Import-Module "$VsPath\Common7\Tools\Microsoft.VisualStudio.DevShell.dll"
Enter-VsDevShell -VsInstallPath $VsPath -SkipAutomaticLocation -DevCmdArguments '-arch=x64 -host_arch=arm64' | Out-Null
$env:VCPKG_ROOT = $vcpkg
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + $env:Path

Push-Location $cs
try {
    Invoke-Native { cmake --preset ALL -DVCPKG_HOST_TRIPLET=x64-windows-static-md-release }
    Invoke-Native { cmake --build build/ALL --config Release --target CommunityShaders -- /m /v:minimal }
} finally { Pop-Location }

# --- check the artifact, not the exit code
$dll = Join-Path $cs 'build\ALL\Release\CommunityShaders.dll'
$bytes = [IO.File]::ReadAllBytes($dll)
$machine = [BitConverter]::ToUInt16($bytes, [BitConverter]::ToInt32($bytes, 0x3c) + 4)
if ($machine -ne 0x8664) { throw ('built DLL is machine 0x{0:X4}, expected x64 (0x8664)' -f $machine) }
if (-not [Text.Encoding]::ASCII.GetString($bytes).Contains('ARM64 host detected')) { throw 'built DLL lacks the patch log string' }
[pscustomobject]@{
    Dll     = $dll
    Version = (Get-Item $dll).VersionInfo.FileVersion
    SHA256  = (Get-FileHash $dll).Hash
}
Write-Host 'In-game proof the patch engaged: CommunityShaders.log has "[Hooks] ARM64 host detected".'
