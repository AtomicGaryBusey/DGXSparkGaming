# RTX Spark: game results

> Part of the RTX Spark deep dive. Same conventions as [`../dgx/RESULTS.md`](../dgx/RESULTS.md),
> plus the conditions that vary on this platform. **A result without its Prism flags, memory split
> and power state is not comparable with another**, so those are columns, not footnotes. How to
> read each: [`SETUP.md`](SETUP.md#conditions-to-record-with-every-result).

## Tested by AGB

Games personally tested on the RTX Spark (Surface Laptop Ultra, Windows 11 on Arm, Prism).

| Game | API | Performance | Prism flags | Memory split | Power | Notes |
|------|-----|-------------|-------------|--------------|-------|-------|
| **The Elder Scrolls V: Skyrim Special Edition** | DX11 | Locked 60 fps (the game's vsync cap), never below it from the cart ride through the Helgen dragon attack, Ultra, 3270x2180. GPU about 60%, CPU 15-20% system-wide | Default (`SkyrimSE.exe`). Also `HIGHDPIAWARE`, a Windows display setting, not Prism | 64/64 | Balanced, AC | Vanilla 1.7.104 (Steam build 24914197), no mods: the baseline for a modding build. **Needs the DPI override:** at 200% scaling the game otherwise shows only the top-left quarter of its frame. Numbers come from two overlays that agreed (Steam, NVIDIA). There is no frame-time capture. Driver 621.47, Windows 28000.3620. Evidence: [`evidence/2026-12-01-skyrimse-vanilla-baseline/`](../../evidence/2026-12-01-skyrimse-vanilla-baseline/). **Since 2026-12-02 the install is downgraded to 1.6.1170** for the SKSE plugins (Engine Fixes has no 1.7.104 build), so modded-stage results are on a different exe from this row: [`evidence/2026-12-02-skyrimse-downgrade-1.6.1170/`](../../evidence/2026-12-02-skyrimse-downgrade-1.6.1170/). **Stage 2** (SKSE 2.2.6, Engine Fixes, Crash Logger) loads and plays. **Stage 3:** Community Shaders 2.0.1 as shipped crashes at startup on Windows on Arm (`EXCEPTION_ILLEGAL_INSTRUCTION` in `d3d11.dll`: its x64 Detours patches ARM64EC code reached through COM vtables). It runs with a 31-line source patch (vtable slot swap on ARM64 hosts), built by `tools/build-community-shaders-arm64.ps1`: [`evidence/2026-12-02-skyrimse-cs-arm64ec-crash/`](../../evidence/2026-12-02-skyrimse-cs-arm64ec-crash/). **Stage 3 complete:** the CS Upscaling add-on 1.4.0 runs DLSS (DLSS 4.5 per log; NVIDIA's on-screen indicator seen) and AMD frame generation through its D3D12 proxy (log line present). On DLSS Balanced + frame generation the overlay showed 88–118 FPS (base rate about half that), Quality + frame generation 86–100. Both are overlay ranges, not a frame-time capture. Frame generation needs Windows **Dynamic refresh rate off** and CS's **Force Enable Frame Generation** on, because its `>= 120` Hz check rejects this panel: [`evidence/2026-12-02-skyrimse-stage3-dlss-fg/`](../../evidence/2026-12-02-skyrimse-stage3-dlss-fg/). **TODO:** frame-time capture; FG visual A/B; vanilla re-check on 1.6.1170 at a true 120 Hz; stage 4 |

*The probe results are in [`PRISM.md`](PRISM.md).*

- *Prism flags*: the exact `Set-PrismFlags.ps1 -Path` output for the exe that was launched, or
  "Default". Name the exe if it is not the obvious one.
- *Memory split*: e.g. "64/64" (system/GPU GB).
- *Power*: plan + AC/battery, e.g. "Balanced, AC".
- *Notes*: engine + render path, launch options, the driver and Windows build if they differ from
  [`SETUP.md`](SETUP.md), caveats. Prefix follow-ups with **`TODO:`**.

## Known Issues

| Game | Prism flags | Issue |
|------|-------------|-------|

*None recorded yet.* A failure needs a diagnosis, not just "crashes", and a check for
Kernel-Power 41 first (see [`SETUP.md`](SETUP.md#hazards)).

## Test plan

In order, from [`../../notes/2026-11-12-rtx-spark-transfer-research.md`](../../notes/2026-11-12-rtx-spark-transfer-research.md).
Each first test runs at Prism Default. Where a setting is suggested, run it again with that one
setting changed.

| Title | Why | Setting to try after Default |
|---|---|---|
| **Quake 4** | id Tech 4: 32-bit OpenGL (precondition met here) plus x87 stack checks. It prints its x87 environment before dying; set `logFile 2` | Disable floating point optimization |
| **Prey (2006)**, **DOOM 3** | same engine family | same |
| **Red Dead Redemption 2** | control for the DGX `FLT_INVALID_OPERATION` diagnosis | Disable floating point optimization, if it fails |
| **Elden Ring** | control for an undiagnosed DGX failure (DX12, anti-cheat) | — |
| No Man's Sky, Halo Infinite | same, undiagnosed on DGX | — |
| A Ubisoft Connect title | the launcher crashes on DGX | — |
| Black Myth: Wukong | Wave64 shaders were rejected by VKD3D on DGX; native D3D12 here | — |
| Cyberpunk 2077 | performance reference; DLSS path | — |

A title tested on both platforms also gets a row in [`../COMPARISON.md`](../COMPARISON.md).
