# RTX Spark: tooling parity with the DGX Spark, the gaps, and the plan

**Written 2026-12-02.** The DGX Spark side of this project has about 40 tools, three guard hooks
and a set of procedures, each written after a specific mistake (see [`../../CLAUDE.md`](../../CLAUDE.md)
and [`../../tools/README.md`](../../tools/README.md)). The RTX Spark side has the Prism flag tools,
the probe kit and `Set-NgxLogging.ps1`, and records everything else by hand. This page maps each
DGX tool, test, technique and source of telemetry to its Windows equivalent, names the gaps, and
sets out the plan to close them.

**Method.** The DGX inventory comes from `CLAUDE.md`, `tools/README.md` and the scripts
themselves. The Windows side was checked on this laptop on 2026-12-02 (Windows 28000.3620,
driver 621.47). The **Checked** column says what was actually run here. Everything else is a
plan, and the plan says what would show each item works.

## What carries over and what does not

The DGX translation stack is Proton/Wine → DXVK/VKD3D → FEX or Box64 → Vulkan. The RTX Spark
runs DirectX natively on NVIDIA's Windows driver, and only the CPU side is translated, by Prism.
Three consequences shape everything below:

1. **Most DGX failure signatures do not exist here** (Wine CRT, FEX thunks, DXVK state caches).
   Their tools have no job on this side. Several *ideas* still transfer: "which runtime did I
   actually measure", "is the cache warm", "control every log line against a working title".
2. **"Which runtime" has a new answer.** A Windows game process can be native ARM64, ARM64EC
   (War Thunder ships one), x64 under Prism, or x86 under Prism. Prism flags are this platform's
   equivalent of choosing FEX or Box64. A result has to record which one the process *was*, not
   which exe was intended.
3. **Windows itself adds variables the DGX never had:** DPI scaling (Skyrim showed a quarter of
   its frame until `HIGHDPIAWARE`), fullscreen optimisations, HAGS, Game Mode, VBS/Memory
   integrity, Windows Update changing Prism between runs, and the shared CPU+GPU power envelope.

## The map

Status: **✅ equivalent exists and is checked here** · **🟡 partial, or exists but not wired in** ·
**❌ gap** · **— not applicable on Windows**.

### Launch, run manifest and teardown

| DGX | What it guarantees | Windows equivalent | Status | Checked |
|---|---|---|---|---|
| `game-run.sh` | every launch logs its runtime, conditions, telemetry and a `run.json` | none yet; conditions written by hand (see [`SETUP.md`](SETUP.md)) | ❌ | — |
| systemd cgroup scope (atomic teardown) | nothing survives the test | a Job Object can't contain a Steam-launched game (Steam is the parent). Closest: a process-tree snapshot before/after, and close by PID | 🟡 | — |
| `run.json` `runtime_actual` | proves FEX vs Box64 | the process's real architecture, from `GetProcessInformation(ProcessMachineTypeInfo)` / `IsWow64Process2`, plus the Prism flags read back | ❌ | the War Thunder ARM64EC finding shows why it matters |
| shader-cache warmth pre-flight | first run measures compilation | three caches here: the NVIDIA DX cache (`%LOCALAPPDATA%\NVIDIA\DXCache`), `%LOCALAPPDATA%\D3DSCache`, and **Prism's own translation cache** (`C:\Windows\XtaCache`, see `Test-PrismAppCache.ps1`). Rule: take the second run | 🟡 | caches exist; not measured |
| load-average pre-flight | noisy box, noisy result | `\Processor(_Total)\% Processor Time` from `Get-Counter`, plus "is a game / Vortex / an installer already running" | ❌ | counter exists |
| `fix-steam-launcher.sh`, `box64-swap.sh`, `sync-rootfs-nvidia.sh`, Proton runtime checks | DGX-only traps | — | — | — |
| `make-launcher-shim.sh` | replace a broken launcher with a 10 KB PE that waits | the same idea works on Windows. Needs a local PE toolchain (not installed; LLVM has an ARM64 winget build) or cross-building on the DGX | 🟡 | `LLVM.LLVM` ARM64 installer present |

### Frame timing and performance telemetry

| DGX | Windows equivalent | Status | Checked |
|---|---|---|---|
| MangoHud CSV (frame times) | **PresentMon** (Intel, MIT): an ETW-based CSV of every present, for any API, no injection. No ARM64 build in winget (x64 only, runs under Prism; ETW is the kernel's, so emulation should not distort timestamps, but this has to be **checked against a known cap**). CapFrameX (x64) is a GUI over PresentMon | ❌ | `Intel.PresentMon.Console` 2.6.0 x64 only |
| `DXVK_HUD` (on-screen) | Steam FPS counter, NVIDIA overlay (Alt+R). Both used for the Skyrim baseline, and they agreed. On-screen only, no file | ✅ | Skyrim baseline |
| `gpu.csv` from `nvidia-smi` | **the same tool, native here.** Returns utilisation, memory, power draw, temperature and clocks. **Pitfall:** it lists a second device, `NVIDIA NPU`, so query `-i 0` | ✅ | 2026-12-02: `0.73 W, 50.98 C, 793 MHz` idle |
| per-process GPU (none on DGX) | inbox perf counters `GPU Engine` (per process, per engine: 3D, compute, copy) and `GPU Process Memory`. Better than the DGX has | ✅ counter sets present | not sampled in a run yet |
| CPU delta per process (`watch-run.sh`) | `Get-Process` `TotalProcessorTime` deltas, and **per-thread** `\Thread(game*)\% Processor Time`. Per-thread matters here: a whole-system 15-20% (the Skyrim figure) can hide one saturated, emulated thread | ❌ | — |
| `bench-ab.sh` (A/B two Protons) | A/B two **Prism modes** (or the x64 vs ARM64EC build when a game ships both), PresentMon CSVs, second run of each | ❌ | — |
| "where does the CPU time go" (FEX JIT, unmeasured) | **`wpr.exe` is inbox.** A CPU-sampling trace attributes time to `xtajit64.dll` (translation), translated code, and native ARM64X system DLLs. That is a direct measure of Prism's overhead, which the DGX side has never had for FEX. Analysing it needs Windows Performance Analyzer (WPA). The ADK has no ARM64 package; whether the Store build of WPA runs here is **unverified** | 🟡 | `wpr.exe` present |
| power and thermals | `nvidia-smi` power/temperature for the GPU. The CPU side: `\Processor Information(_Total)\% Processor Performance` (throttling), and battery discharge rate. Power is shared, so log both | 🟡 | GPU side works |

### Diagnosis after a failure

| DGX | Windows equivalent | Status | Checked |
|---|---|---|---|
| `find-logs.sh` (every artifact, and the ABSENT ones) | the same idea, different places: the game folder, `Documents\My Games\…`, `%LOCALAPPDATA%\CrashDumps`, WER `ReportArchive`/`ReportQueue`, the Application and System event logs, Steam's `logs\`, NGX logs (`Set-NgxLogging.ps1`), SKSE/Crash Logger logs | ❌ | — |
| `run-report.sh` (known signatures, this run's evidence only) | a Windows signature list: Application Error 1000/1001 (faulting module + offset, including `xtajit64.dll`, which is Prism's own fault), **Kernel-Power 41** (already a known hazard here), Display 4101 / `nvlddmkm` (TDR), `LiveKernelReports`, anti-cheat refusals, WER buckets. Scoped to the run's time window | ❌ | — |
| `signature-check.sh` (control a log line against a working title) | the script already reads `STATUS_FILE=` and runs under Git Bash. It needs a Windows log source (event-log exports archived per run) to search | 🟡 | — |
| `capture-hang.sh` (wchan census + backtraces) | **Sysinternals ProcDump** (`-ma`, `-h` = hung window) and **WinDbg** (`!analyze -v`), both with ARM64 builds. The wchan census becomes **Wait Chain Traversal** (the API behind Resource Monitor's "Analyze wait chain"), which names what each thread waits on. Unlike FEX, Prism dumps are symbolizable: system DLLs have public symbols | ❌ | Sysinternals and WinDbg ARM64 installers present |
| `wine-dll-loadtest.sh` (names the faulting module) | a tiny loader exe per architecture, plus **loader snaps** (`gflags +sls`, shown in the debugger) and Process Monitor for search-path misses. Prism adds one trap: an ARM64 process cannot load an x64 DLL, but ARM64EC can | ❌ | — |
| `pick-runtime.py` (render API + which JIT) | a PE reader: machine, **ARM64EC detection** (CHPE metadata pointer, already worked out for War Thunder), imports (`d3d9/11/12`, `opengl32`, `vulkan-1`), and anti-cheat markers (EAC, BattlEye, kernel drivers). Predicts native / ARM64EC / emulated and flags kernel anti-cheat | ❌ | the CHPE method is in memory notes |
| `find-logs` for NGX/DLSS | `tools/win/Set-NgxLogging.ps1` (`-On -Verbose2 -Indicator`, `-Off`) | ✅ | War Thunder NR log |
| `img-diff.py` | the same script, run with Python and Pillow | ✅ | War Thunder NR pair |
| `mousefeel.sh` + `mousefeel32.c` | `mousefeel32.c` is a Win32 program and should build here unchanged. The control becomes Raw Input (`WM_INPUT`) instead of `xinput`, and the acceleration question becomes Windows' "Enhance pointer precision" | 🟡 | — |

### Controlled experiments and config

| DGX | Windows equivalent | Status |
|---|---|---|
| `config-snapshot.sh save/diff` | the files games rewrite (`SkyrimPrefs.ini`, War Thunder `config.blk`, …) **plus registry state**: the Prism `Layers` value, NGXCore keys, and the NVIDIA driver profile (readable with NVIDIA Profile Inspector, x64, MIT) | ❌ |
| `experiment.sh` (one change, inputs recorded, drift diffed) | the same structure in PowerShell, with `Set-PrismFlags.ps1` as one of its setters | ❌ |
| `ab-runtime.sh`, `run-both.sh` (FEX vs Box64) | Prism mode A vs B on the same exe; `Measure-PrismFlagEffects.ps1` already does this for the probes | 🟡 probes only |
| `isa-probe`, `tools/probes/` | `build-rtx-spark-kit.sh` builds them as PE (on the DGX) | ✅ run 2026-12-01 |
| `x87-fuzz.py` | runs where a PE build exists; the fuzzer is Python | 🟡 |
| `pick-test-game.sh`, `appinfo.py` | work in principle. `appinfo.py` hardcodes the Linux Steam path. Read `HKCU\Software\Valve\Steam\SteamPath` instead | 🟡 patched copy used once |
| `setup-steamcmd.sh` | SteamCMD for Windows (x86, Chocolatey). Install pending | ❌ |
| `idtech4-prep.sh` | the config side (`logFile 2`) is engine-level and carries over unchanged | 🟡 |

### Guard rails

| DGX | Windows equivalent | Status |
|---|---|---|
| `guard-bash.sh` (no `timeout` around a launch, no `pkill -f`, no bare `-applaunch`) | the hooks run under Git Bash here (38 cases pass), but the rules are about Linux commands. The Windows counterparts: no `Start-Process steam://rungameid/…` outside the launcher; no `Stop-Process` by name pattern, because matching a `CommandLine` in CIM matches your own shell exactly as `pgrep -f` does | 🟡 |
| `guard-foreign-files.sh` | extend the list with this side's foreign-owned files: `SkyrimPrefs.ini`/`Skyrim.ini`, Vortex's `plugins.txt`, War Thunder `config.blk`, and anything under a Vortex-managed folder | 🟡 |
| `commit-claim-guard.sh`, the `log-result` skill | platform-independent | ✅ |

## Windows-only variables to record (not in any DGX tool)

Each of these can change a result, and none appears in `run.json` on either side:

| Variable | Read it with | Notes |
|---|---|---|
| DPI override on the exe | `Set-PrismFlags.ps1 -Path` (shows `[other layers kept: …]`) | Skyrim needed `HIGHDPIAWARE` |
| Fullscreen optimisations | the same `Layers` value (`DISABLEDXMAXIMIZEDWINDOWEDMODE`) | changes the present path PresentMon reports |
| Hardware-accelerated GPU scheduling | `HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers` `HwSchMode` (2 = on) | read 2 on 2026-12-02 |
| Game Mode | `HKCU:\Software\Microsoft\GameBar` `AutoGameModeEnabled` | value absent on 2026-12-02 (Windows default) |
| VBS / Memory integrity | `Win32_DeviceGuard.SecurityServicesRunning` | record, don't change: it is a security setting |
| Windows Update since the last run | the build + UBR already in `SETUP.md`, and the Prism DLL versions | Prism ships with Windows; pause updates for the length of a comparison series |
| Which architecture ran | see "run.json `runtime_actual`" above | |
| HDR / Auto HDR, VRR | Display settings | affects screenshots and `img-diff` |

## The plan

Ordered so each step is usable on its own, and each tool is proven on a title with a known answer
before it is trusted: **Skyrim vanilla holds the 60 fps vsync cap**, so a frame-time tool that does not
report ~16.7 ms there is wrong. That is this side's "measure the measurement".

### Step 1: configuration (no installs; one admin script)

1. **Full crash dumps for games.** WER `LocalDumps` (`HKLM:\SOFTWARE\Microsoft\Windows\Windows Error
   Reporting\LocalDumps\<exe>`, `DumpType 2`, a dump folder outside the game) for each exe under
   test. Admin, so it goes in an admin hand-off script that also prints what it set.
2. **Pause Windows Update during a comparison series**, and record build + UBR + Prism DLL versions
   with every run, so a Prism change between runs is visible.
3. **A conditions reader**, `Get-RunConditions.ps1`: everything in `SETUP.md`'s table plus the
   Windows-only table above, as JSON. It becomes the core of the launcher in step 3.

### Step 2: installs (all user-mode, AGB approves each source)

| Tool | Source | Architecture | Why |
|---|---|---|---|
| Sysinternals Suite | winget `Microsoft.Sysinternals.Suite` | ARM64 | ProcDump, Process Monitor, Process Explorer, DebugView, ListDLLs |
| WinDbg | winget `Microsoft.WinDbg` | ARM64 | dump analysis, loader snaps |
| PresentMon console | Intel's GitHub releases (check for an ARM64 asset first), else winget x64 | x64 under Prism if no ARM64 | frame times |
| LLVM (clang, lld) | winget `LLVM.LLVM` | ARM64 | build probes and shims here instead of on the DGX |
| SteamCMD | Chocolatey | x86 | already pending |
| RenderDoc *(optional)* | winget, x64 only | x64 | frame capture; Community Shaders already bundles its DLL |
| NVIDIA Profile Inspector *(optional)* | GitHub (MIT), x64 | x64 | read the driver profile into a snapshot |

**Check before relying on it:** PresentMon x64 under Prism must report the Skyrim cap
(~16.7 ms, no outliers beyond what the overlay showed). If it doesn't, it isn't used.

### Step 3: scripts

Generic Windows-on-Arm tools go in the public **Windows-on-ARM-Tools** repo; game-testing
glue that depends on this repo's layout goes in `tools/win/`.

| Script | Home | Equivalent of | Done when |
|---|---|---|---|
| `Get-ExeArch.ps1` | WoA-Tools | `pick-runtime.py` | correct on SkyrimSE.exe (x64), War Thunder's `win-arm64ec\aces.exe` (ARM64EC) and `win64\aces.exe` (x64) |
| `Get-ProcessArch` (inside the launcher) | WoA-Tools | `runtime_actual` | reports ARM64EC for a running War Thunder |
| `Start-GameRun.ps1` + `run.json` | `tools/win/` | `game-run.sh` | a Skyrim run produces run.json + PresentMon CSV + `nvidia-smi -i 0` CSV + per-thread CPU CSV, and the launcher **lists every file it promised and fails if one is missing** |
| `Watch-GameRun.ps1` | `tools/win/` | `watch-run.sh` | tells HUNG from LOADING on a real hang (CPU delta + `Responding` + log growth) |
| `Find-GameLogs.ps1` | `tools/win/` | `find-logs.sh` | lists present and ABSENT artifacts for Skyrim and War Thunder |
| `Get-RunReport.ps1` | `tools/win/` | `run-report.sh` | finds a deliberately caused crash (a probe that faults) and its faulting module; flags Kernel-Power 41 and TDRs in the run window |
| `Save-ConfigSnapshot.ps1` / `Compare-ConfigSnapshot.ps1` | `tools/win/` | `config-snapshot.sh` | shows the change when the Skyrim launcher rewrites `SkyrimPrefs.ini` |
| `Invoke-Experiment.ps1` | `tools/win/` | `experiment.sh` | one Prism flag A/B on a probe, inputs and drift recorded |
| `Capture-Hang.ps1` | WoA-Tools | `capture-hang.sh` | dump + wait chains of a probe that deadlocks on purpose |
| `Measure-PrismShare.ps1` | WoA-Tools | none (new) | a WPR CPU trace of a run says what fraction of samples were in `xtajit64.dll`; validated on a native ARM64 control (≈0%) and an x64 CPU-bound probe (well above 0) |
| `mousefeel` port | `tools/probes/dinput/` | `mousefeel.sh` | Raw Input control and DirectInput agree on a spin-one-way test |
| `appinfo.py` Steam path | `tools/` | `appinfo.py` | same output on both platforms |

### Step 4: guard rails

- Add the Windows foreign-owned files to `guard-foreign-files.sh`, and the PowerShell launch/kill
  rules to `guard-bash.sh` (or a PowerShell-specific guard), each with cases in `test-guards.sh`.
- `SETUP.md`'s "record by hand" note goes away once `Start-GameRun.ps1` is the only way a test
  is launched, as `game-run.sh` is on the DGX.

### What will stay a gap

- **Prism has no log.** There is no `PROTON_LOG` or `WINEDEBUG` equivalent for the emulator.
  WPR sampling (step 3) and the probes are the substitutes, and the per-exe flags are the only
  controls.
- **Kernel-mode anti-cheat** cannot be emulated or worked around, and shouldn't be. A failure
  there is recorded as an anti-cheat result, not a Prism result.
- **Atomic teardown of a Steam-launched game.** Windows has no equivalent of putting a
  Steam-launched game in our own cgroup. Snapshot and close by PID instead.

## Coordination

This page is owned by the RTX Spark session. Changes to the shared guard hooks (step 4) touch
files both sessions use, and are announced to the ZGX session before they land.
