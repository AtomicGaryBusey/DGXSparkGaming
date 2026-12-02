# RTX Spark: setup, conditions and hazards

## The machine (measured 2026-12-01)

Full table, with how each value was read: [`../SPARK-PLATFORM.md`](../SPARK-PLATFORM.md#rtx-spark-not-a-fixed-platform-measured-2026-12-01).
In short:
- Surface Laptop Ultra, Windows 11 Pro 26H1 build 28000.3620, ARM64.
- GPU PCI `10DE:2E03` (6,144-core N1X), driver 32.0.16.2147 (OpenGL reports `NVIDIA 621.47`).
- 20 cores, no SMT.
- 128 GB installed, **split 64/64** (Windows 63.98 GB; GPU 64,000 MiB).

## Conditions to record with EVERY result

On the DGX Spark these are constants. Here they are variables, and a result is only comparable
with another result taken under the same ones.

| Condition | Why it matters | How to read it |
|---|---|---|
| **Prism flags on the game's exe** | Changes x87 precision, CPUID, CHPE, self-modifying code and core count (see [`PRISM.md`](PRISM.md)) | `tools\Windows-on-ARM-Tools\prism-flags\Set-PrismFlags.ps1 -Path <game.exe>` |
| GPU memory split | Adjustable in the NVIDIA app; bounds VRAM | `nvidia-smi --query-gpu=memory.total --format=csv` |
| Driver | Changes between results | `nvidia-smi --query-gpu=driver_version --format=csv` |
| Windows build | Prism changes with Windows updates | `(Get-CimInstance Win32_OperatingSystem).BuildNumber` plus `UBR` from `HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion` |
| Power plan | Shared CPU+GPU power envelope | `powercfg /getactivescheme` |
| AC or battery | Same reason | `(Get-CimInstance Win32_Battery).BatteryStatus` (2 = on AC) |
| **Dynamic refresh rate** (Settings → Display → Advanced display) | When it's on, the desktop mode is "60 Hz or 120 Hz" and games see **60 Hz**: vsync locks to 60, and frame generation that requires ≥120 Hz turns itself off. Found on Skyrim, 2026-12-02 | the Settings page; `Get-CimInstance Win32_VideoController` is **not** reliable here |
| Resolution / display | As on DGX | the game's own settings |

A Windows-side launcher that records all of these automatically, the counterpart of the DGX's
`tools/game-run.sh` and `run.json`, is **not built yet**. Until it is, record them by hand in the
result row. The plan for it, and for the rest of the DGX tooling, is in [`TOOLING.md`](TOOLING.md).

## Setting and proving a Prism mode

Prism's per-program settings live at `HKCU\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers`,
value name = the exe's full path, data `~ FLAG …`. Set them with
`tools\Windows-on-ARM-Tools\prism-flags\Set-PrismFlags.ps1`, not with the dialog: it reads every
change back, and its output is the proof of which mode the run used.

```powershell
$t = '.\tools\Windows-on-ARM-Tools\prism-flags\Set-PrismFlags.ps1'
& $t -List                                              # all 15 flags, the dialog option, the measured effect
& $t -Path 'C:\Games\Quake 4\Quake4.exe'                # current mode (record this)
& $t -Path 'C:\Games\Quake 4\Quake4.exe' -Add ARM64ENABLESTRONGFLOAT
& $t -Path 'C:\Games\Quake 4\Quake4.exe' -Clear         # back to Prism defaults
```

**Change one setting at a time.** A win with three set at once teaches nothing. **Set flags on the
exe the launcher actually starts.** A launcher stub and the real game exe are different paths,
and therefore different settings.

## Hazards

- **Hard power-offs under sustained all-core load** were reported for this laptop model by
  StorageReview (Kernel-Power 41, no dump). Before blaming a game for a "crash", check Event
  Viewer → Windows Logs → System for Kernel-Power 41 at that time. Not yet seen on this unit.
- **Kernel-mode anti-cheat** needs an ARM64 driver from its vendor; Prism never emulates kernel
  code. A game that fails at anti-cheat says nothing about Prism.
- **Windows traps that cost time on day one** (the Microsoft Store `python3` placeholder,
  inherited PATH, pwsh argument passing, registry cmdlets treating `-Name` as a wildcard):
  [`../../tools/README.md`](../../tools/README.md), RTX Spark section.
