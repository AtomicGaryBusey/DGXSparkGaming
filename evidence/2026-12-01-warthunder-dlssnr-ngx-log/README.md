# War Thunder: an official DLSS 5 Neural Rendering integration, logged (RTX Spark, 2026-12-01)

**Why:** on the DGX Spark, NR loads under Linux/FEX but never changes the image, and nobody
knew what a real integration feeds it. War Thunder ships an official integration. Its NR runtime
wrote this log with NVIDIA's own logging switch (`tools/win/Set-NgxLogging.ps1 -On -Verbose2
-Indicator`), with nothing injected into the game.

## Run

- War Thunder (Steam 236390), the game's `win-arm64ec` build, `aces.exe`, under BattlEye.
- `win-arm64ec\nvngx_dlssnr.dll` 310.9.16 (`Build v310.9.16 CL 39025366`), loaded by `aces.exe`.
- 3270x2180, RTX Spark N1X, driver 621.47, Windows 28000.3620.
- AGB: tank test drive, NR on, then off. Steam screenshots (F12) at 23:51:07 (NR on) and
  23:51:34 (NR off), same parked view. Frame rate per AGB: **about 40 fps off, about 19 fps on**.
- **The game's graphics menu says NR needs DLSS on** (AGB, 2026-12-02). An earlier screenshot
  (23:50:19) was taken with NR switched on but DLSS off, at about 40 fps. The log agrees: there is
  no `CreateFeature` until 23:50:53, after DLSS was enabled. So NR does nothing without DLSS, and
  the on/off pair below (DLSS on in both) differs only in NR.
- **Frame rate in each shot** (AGB, read from an overlay): DLSS off, NR on but inactive, about 40.
  DLAA + NR, about 19. DLAA, NR off, about 40. So DLAA costs almost nothing here, and **NR alone
  takes about 40 → 19 fps, about 27 ms per frame at 3270x2180** (1/19 s − 1/40 s). These are rounded
  overlay readings, not a frame-time capture.

## What the log says ([`nvngx_dlssnr_310_9_16.log`](nvngx_dlssnr_310_9_16.log), 1383 lines)

1. **No GPU rejection.** `SetGPUArch ... m_gpuArch = 0x1b0`, then the CUDA kernels load
   (`NGXCubinD3D12`, "CuModule kernel path", PRODUCTION). There is no "Unsupported GPU architecture" line.
2. **Feature creation** at 23:50:53: `CreateFeature begin requested resolution 3270x2180 (network
   3270x2180)`. Two network configs are available, `CC_Control_History_Blend_Quantize_With_Teacher_honest_tench_2026_07_04_22_30_weights`
   and `hnet-crazy-cuckoo-small-fp8` (both backbone `crazy-cuckoo`). The game asks for `preset=2`,
   which maps to `hnet-crazy-cuckoo-small-fp8`. The weight heap is 77 tensors, 108.6 MB, and the
   total NR allocation is about 804 MB (CG2RPool 478 MB, two 54.4 MB 2D textures:
   `dlssnr_prev_output`, `dlssnr_network_output_scratch`). `Resources managed by host: true`.
3. **Inputs per evaluate:** `Color`, `MVec`, `Depth`, `Output`, `intensity=1.00`, `reset`. The
   next line gives subrects: `color (0,0 3270x2180) mvec (0,0 3270x2180) scale (3270.00,2180.00)`.
   **No exposure, no other buffer, appears in any line.** Color and Output alternate between two
   pairs (double-buffered); MVec is one buffer; Depth alternates between two.
4. **Resolution:** the network runs at the **output** resolution, 3270x2180, and colour comes in
   at 3270x2180. So NR runs on a full-resolution image: after upscaling, or with upscaling off.
   This log alone does not say which, because no DLSS-SR log was written.
5. **Cadence:** 663 evaluates from 23:50:54 to 23:51:24, 17-25 per second. That matches about 19 fps, so
   **one evaluate per frame**. `reset=1` once (the first), `reset=0` for the other 662.
6. **Lifecycle:** evaluates stop at 23:51:24, when AGB turned NR off. The feature and all its
   resources are released at 23:52:01, when the game quit.

Not in this log: any `DLSSNR.*` parameter values (for example `ScalingRatio`). This runtime logs
the resources and intensity, not the parameter block.

## Did it change the pixels?

Yes. In the same parked view, with NR on against off: mean absolute difference 14.9 / 12.9 / 11.3
(R/G/B). 18.5% of pixels differ by more than 16, and 5.7% by more than 48.
[`crop-on.png`](crop-on.png) and [`crop-off.png`](crop-off.png) are the centre crops.
[`diff-x4.png`](diff-x4.png) is the difference, amplified 4x and scaled to a third. On the
static tank, NR-on shows stronger surface detail and weathering. **Confounds:** wind-animated
trees and grass, and HUD text that changed between the two shots, also show up in the diff. So
the percentages are an upper bound on what NR did. The tank-surface difference is the clean part.

The full screenshots are not committed (game imagery). They stay in AGB's Steam folder, under
`760\remote\236390\screenshots\20261201235107_1.jpg` and `20261201235134_1.jpg`.
The NR DLL itself is licensed with the game and is **not** in this repo.
