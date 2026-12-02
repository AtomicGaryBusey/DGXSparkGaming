# Skyrim Special Edition, vanilla baseline on the RTX Spark (2026-12-01)

Stage 1 of the modding build: the unmodded game, so every later stage has something to be
compared with.

## What was run

- Skyrim SE **1.7.104.0**, Steam build 24914197, AppID 489830. Base game, the three DLCs, and the
  four free Creation Club files that ship with it. No mods, no SKSE.
- Started from Steam, through `SkyrimSELauncher.exe`, which detected the **Ultra** preset. AGB kept it.
- 3270x2180 borderless (`bFull Screen=0`, `bBorderless=1`), TAA on, 4096 shadow maps.
  [`SkyrimPrefs.ini`](SkyrimPrefs.ini) is the file the launcher wrote.
- Prism at **Default**. The only compatibility setting is `~ HIGHDPIAWARE` (see below).
  [`conditions.txt`](conditions.txt) has the `Set-PrismFlags.ps1` readout, exe hash, driver,
  Windows build, power state and display.

## The one setting it needed

The panel runs at 200% scaling (AppliedDPI 192). On the first launch the game showed only the
**top-left quarter** of its frame, while the alt-tab thumbnail showed the whole frame. The game
is not DPI-aware, so Windows enlarged its 3270x2180 frame 2x. Setting Compatibility → *Override
high DPI scaling behavior: Application* (`~ HIGHDPIAWARE` in the same `Layers` value Prism uses)
fixed it on the next launch. This is a Windows display setting, not a Prism one.
`Set-PrismFlags.ps1` keeps it, and reports it as `[other layers kept: HIGHDPIAWARE]`.

## What was observed (by AGB)

- Frame rate: **60 fps from the cart ride through the Helgen dragon attack and the escape through
  the keep, never below 60.** Read on two independent overlays, Steam's in-game counter and the
  NVIDIA overlay (Alt+R), which agreed.
- NVIDIA overlay: **GPU about 60%**, **CPU 15-20%** for the whole system (20 cores).

## What this does and does not show

- 60 is the game's own cap (vanilla Skyrim uses vsync, because its physics breaks above 60). So
  this says the cap was never missed. It does not say how far above 60 the machine could go.
- The CPU figure is a whole-system average. It can hide one saturated thread. The fact that the
  frame rate never dropped is the stronger evidence that Prism was not the limit here.
- There is no frame-time log. The figures are AGB reading two overlays, not a capture. A
  frame-time capture showing drops below 60 in Helgen would contradict this result.
- Visuals: AGB watched it, full screen at native resolution after the DPI fix. No screenshots.
