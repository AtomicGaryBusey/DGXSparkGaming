# Skyrim SE stage 3 on RTX Spark: DLSS + AMD frame generation running (2026-12-02)

Follows [`../2026-12-02-skyrimse-cs-arm64ec-crash/`](../2026-12-02-skyrimse-cs-arm64ec-crash/), which got
Community Shaders running. This run adds the CS **Upscaling** add-on 1.4.0 (Nexus 156952, file
758189). Played by AGB.

## Setup and conditions

| | |
|---|---|
| Game | Skyrim SE 1.6.1170, `skse64_loader.exe` via Vortex, borderless 3270x2180 |
| Mods | SKSE 2.2.6, Address Library, Engine Fixes 7.0.20 + preloader, Crash Logger 1.27.0, Community Shaders 2.0.1 **with our ARM64 patch**, Upscaling 1.4.0 |
| Upscaling settings (`SettingsUser.json`) | DLSS, `qualityMode` 2 = Balanced (CS `Upscaling.h`: 1 Quality, 2 Balanced, 3 Performance), `frameGenerationForceEnable` 1, frame generation on (default) |
| Prism flags | none (Prism defaults) on `SkyrimSE.exe`; `HIGHDPIAWARE` layer kept |
| Display | 120 Hz, **Dynamic refresh rate OFF** (see below) |
| Driver / Windows / power | 621.47 / 28000.3620 / Balanced, AC |
| Memory split | 64/64 |

**Signatures checked before install** (archive SHA-256 `AC089585…3898`): the 6 NVIDIA DLLs (`nvngx_dlss.dll`
310.5.2; Streamline `sl.*` 2.10.3) are Authenticode-valid, signed by NVIDIA Corporation, and the 2 FidelityFX DLLs
by Advanced Micro Devices. There are no unsigned binaries in the archive. The deployed copies were re-checked: all Valid.

## What was observed

1. **DLSS runs.** NVIDIA's own on-screen DLSS indicator appeared in-game (lower left). It draws
   only while NGX evaluates DLSS, so it is a DLSS-specific signal, not a generic hook count. Log:
   `[Streamline] Newer RTX GPU detected, DLSS 4.5 will be used instead of DLSS 4.0`.
2. **Frame generation runs** (`CommunityShaders.log`):
   ```
   [Frame Generation] Frame Generation enabled, using D3D12 proxy
   [DX12SwapChain] Swap chain format negotiation: attempted=24, negotiated=24, fallback=false
   ```
   Control: the previous run (`CommunityShaders-run2-noFG.log`), identical except Force Enable
   off, has no such line. Its menu showed "Frame Limit" greyed out (it is disabled unless the D3D12 path is active).
   AGB saw it greyed in that run and enabled in this one.
3. **Overlay frame rate** (AGB, overlay labelled "FG"): DLSS Quality + FG 86–100; DLSS
   Balanced + FG 88–118; "feels smoother" on Balanced. Without FG the game sat at 57–59. GPU
   81% busy, 32 W, 72.7 °C, 1,839 MHz during the Quality + FG run (one `nvidia-smi` sample).
4. Zero `[E]`/`[C]` lines across 567 log lines. No crash.

## Two things that blocked frame generation, and the fixes

- **Windows Dynamic refresh rate.** With it on, Settings shows the desktop mode as "60 Hz or
  120 Hz". The game's vsync then locked to 60 Hz, and CS saw a refresh rate below 120. The
  vanilla baseline's 60 FPS lock probably had the same cause, but that hasn't been re-tested. Turned off by AGB.
- **CS's exact `>= 120` check.** With Dynamic refresh off, the menu read "Detected: 120.00 Hz"
  and *still* warned "Requires a high refresh rate monitor or Force Enable Frame Generation".
  Probably the panel's rate is fractionally under 120, rounded up by `%.2f`, but the exact value
  was not read. "Force Enable Frame Generation" fixes it. Included in the upstream report draft (pending AGB's review).

## Also fixed on the way

`tools/win/Set-NgxLogging.ps1 -Indicator` wrote `ShowDlssIndicator = 1`, copied from NVIDIA's DLSS
SDK `utils/ngx_driver_onscreenindicator.reg`. With 1, nothing appeared over DLSS 310.5.2. 1 only
covers developer DLSS builds; shipping DLLs need `0x400` (1024), the value NVIDIA's driver guide
gives for `__NGX_SHOW_INDICATOR`. With 1024 the indicator appeared.

## What this does NOT show (log-result checklist)

- **No frame-time capture.** The FPS numbers are an overlay's ranges, read by eye, so they are not benchmarks.
  Nothing here supports a claim about frame pacing or latency. With FG the base render rate is roughly half
  the shown rate (about 44–59 on Balanced), and input latency follows the base rate.
- **Visual correctness of FG is unverified.** No screenshot A/B was done. The DLSS indicator proves that DLSS ran, but not
  what it looked like.
- The GPU sample is a single reading on Quality, not Balanced.
- What would falsify the FG claim: the proxy line is absent, or Frame Limit greys out, in a run with
  the same settings. Neither happened.
