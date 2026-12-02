# DGX Spark Steam Gaming Setup

> **Unofficial, not-for-profit fan project — not affiliated with NVIDIA.**
> This is an independent compatibility log and toolset for hardware its authors own. It is not
> affiliated with, endorsed by, or connected to NVIDIA Corporation, HP Inc., Valve Corporation or
> Canonical Ltd. No money is made from it. NVIDIA, DGX, DGX Spark, RTX, GeForce, CUDA, Grace and
> Blackwell are trademarks of NVIDIA Corporation, used here only to identify the hardware and
> software being tested. Full notice: [`NOTICE`](NOTICE).

### Why this exists

The DGX Spark is sold as an AI developer machine. It is also a fixed, ubiquitous, and genuinely
capable piece of gaming hardware that almost nobody has characterised for that purpose — every
unit, from every vendor, is the same GB10 with 128 GB of unified memory, so a result measured on
one applies to all of them.

This log exists so that someone who owns one can find out **what actually runs, and why**, without
repeating a week of somebody else's dead ends. Everything here depends on NVIDIA's ecosystem, and
that dependency is honoured by respecting their IP, saying plainly what this is, and reporting
defects upstream with reproducers rather than complaining about them here. See [`NOTICE`](NOTICE).

> **Tooling:** every script in `tools/` is documented in **[`tools/README.md`](tools/README.md)** — organised by what you are trying to do, with the specific mistake each one exists to prevent.
>
> **Open questions:** **[`docs/OPEN-QUESTIONS.md`](docs/OPEN-QUESTIONS.md)** — what is settled, what is open (ranked, each with its next concrete step), what has been ruled out, and every correction this log has published. Start there if you are picking the work up.
>
> **Evidence:** **[`evidence/`](evidence/)** — run manifests and engine logs behind the claims, each recording which translator actually executed it. **[`workflows/`](workflows/)** holds the multi-agent research scripts; their outputs are in [`notes/`](notes/).
>
> **Diagnostics:** **[`docs/DIAGNOSTICS.md`](docs/DIAGNOSTICS.md)** maps every log, dump and crash artifact this stack produces — per engine, per layer — with the failure signatures we have actually hit and what each one means. Most of it applies to any Proton-on-ARM64 setup, not just a DGX Spark. `tools/find-logs.sh <appid>` prints the live paths for a given title.

## ARM64 Compatibility Guidelines

Games run through a multi-layer translation stack: Game → Proton/Wine → DXVK or VKD3D → FEX-Emu Vulkan thunk → native ARM64 NVIDIA driver. Not all Vulkan extensions are thunked in FEX-Emu, so games that use newer extensions will crash. These guidelines maximize success:

### What Works Best

- **DX11 games** — Translated by DXVK to Vulkan. DXVK uses a mature, well-tested subset of Vulkan that FEX's thunks fully support. This is the sweet spot.
- **Older DX9/DX10 games** — Also go through DXVK, same well-tested path.
- **Proton 11.0 x86-64** — the current default. Supersedes Proton 10.0, which is what the results
  below were recorded on. Keep it x86-64: the ARM64 build drops NVAPI and with it DLSS.

### What Breaks

- **Native Vulkan games** — May use `VK_EXT_descriptor_buffer` and other extensions that FEX's `libvulkan-host.so` doesn't thunk. Calls return null → crash.
- **DX12 games** — Translated by VKD3D-Proton, which may use newer Vulkan extensions (descriptor buffers, etc.) that hit thunk gaps. However, not all DX12 games crash — Witcher 3 Next-Gen DX12 works with full RT and DLSS Frame Gen. The outcome depends on which Vulkan extensions the specific VKD3D-Proton code path uses. Worth testing on a per-game basis.
- **RTX Remix titles** — Dual-process bridge architecture (32-bit client ↔ 64-bit server via shared memory IPC) breaks under x86→ARM64 translation.
- **Proton Experimental** — More aggressive feature usage, less tested on ARM64.
- **Proton 11.0 (ARM64)** for anything GPU-bound — it is fast on the CPU side, and it *does* ship
  dxvk-nvapi, but NGX resolution fails because the aarch64 driver has no `nvidia/wine/nvngx.dll`, so
  DLSS and Frame Generation silently disable
  ([why](#why-the-arm64-build-loses-dlss-diagnosed-on-this-rig-2026-09-05)). On a 273 GB/s part that
  is usually a net loss.

### Key Environment Variables (auto-set by Proton)

- `DXVK_ENABLE_NVAPI=1` — Makes DXVK expose NVIDIA GPU identity (GB10, 93 GB VRAM). Without this, games see "Unknown GPU" or fail detection.
- `Vulkan: 1` in `~/.fex-emu/Config.json` — FEX thunks forward Vulkan calls directly to native ARM64 driver instead of JIT-emulating them. Critical for performance and correctness.
- `fsync` — Wine's futex-based sync, supported by the 6.17 kernel. Active on all working games.

### Troubleshooting Tips

- If a game crashes at startup, try adding `-force d3d11` or `-dx11` to launch options (game-specific flag) to avoid DX12/Vulkan native paths.
- Use **Proton 11.0 x86-64**, not Experimental and not the ARM64 build.
- ~~The `vkGetPhysicalDeviceDescriptorSizeEXT` error in Steam logs is the telltale sign of a FEX thunk gap.~~ **FALSE — refuted 2026-09-07.** Working games emit it (Cyberpunk 16x, Daikatana 4x). It is loader probing, not a fault. See the correction under Known Issues.
- Pressure-vessel Vulkan layer warnings (`nvidia_layers.json not in overrides`) are harmless — they fire on both working and broken games.
- Steam's own GPU topology shows `llvmpipe` — this is normal on ARM64 (the Steam UI runs under FEX). Games inside Proton see the real GPU via DXVK+NVAPI.

## Game Compatibility

### Why DLSS 4 Matters

The GB10's main bottleneck is memory bandwidth (273 GB/s vs ~900+ GB/s on a discrete RTX 5070). Without DLSS, the GPU is bandwidth-starved. With DLSS 4 Multi-Frame Generation, the GPU renders at a lower internal resolution and generates 3 out of every 4 frames via AI on the Tensor Cores — sidestepping the bottleneck entirely. Cyberpunk goes from ~50 FPS to 175+ FPS. DLSS is effectively mandatory for demanding titles.

### Tested by AGB

Games personally tested on this DGX Spark (GB10, Proton 10.0, FEX-Emu, driver 580.126.09).

> These results were recorded on **Proton 10.0 / driver 580.126.09**. The stack has since moved to
> **Proton 11.0-2 / driver 580.173.02** ([Stack Currency](#stack-currency-2026-09-05)); expect minor
> per-title variance and re-verify before treating an old row as gospel.

| Game | API | Performance | Notes |
|------|-----|------------|-------|
| **Age of Empires II DE** | DX11 | Smooth, 39+ min sessions | DX11 via DXVK. GPU detected as NVIDIA GB10 (93 GB VRAM). Clean exits, no crashes. |
| **Balatro** | DX11 | Smooth, fullscreen | No issues. |
| **BioShock Remastered** | DX11 | Smooth, maxed settings | DX11 via DXVK. No issues. |
| **Brotato** | DX11 | Smooth, fullscreen | No issues. |
| **Daikatana** | OpenGL | Excellent — very high framerate, stable visuals, snappy loading | **id Tech 2** (Quake II engine), 2000. **32-bit x86** (`daikatana.exe` = PE32/Intel 80386) through **an unverified runtime** — see the warning below — the Cortex-X925/A725 cores have no 32-bit ARM support at all, so this is pure translation. Renderer is `ref_gl.dll` → Wine `opengl32.dll` → `winex11.drv` → native ARM64 GL: **no DXVK/Vulkan involved**, unlike almost everything else in this table. Steam runs `dxsetup.exe` on first launch (harmless; the game's backends are OpenGL/Glide/PowerVR and never need D3D). 13 `err:` lines in the Proton log, all benign. **⚠️ RUNTIME ATTRIBUTION UNVERIFIED (flagged 2026-09-08).** This row says "FEX's 32-bit path", but on 2026-09-08 a probe measured that FEX can set **0 of 320** pixel formats for any 32-bit Wine program, mapped window or not, while Box64 manages 320/320 — and `ref_gl.dll` imports exactly that path (`SetPixelFormat`, `ChoosePixelFormat`, `wglCreateContext`). Both statements cannot be true. The Daikatana runs predate `run.json`, so they carry **no `runtime_actual`** and no Proton log — only `gpu.csv` and `launch.log` — which is precisely the era this log mis-attributed a Box64 run to FEX. **Do not cite this row as evidence that 32-bit OpenGL works under FEX.** Resolve with `tools/ab-runtime.sh 242980`. |
| **Dark Souls II: Scholar of the First Sin** | DX11 | Smooth, maxed settings | DX11 via DXVK. No issues. |
| **DOOM 64** | KEX | Smooth | KEX engine (SDL2/FMOD). No issues. |
| **DOOM + DOOM II** (remastered) | KEX | Smooth | Non-DOS remastered version. Runs great. |
| **DOOM II** (non-DOS) | KEX | Playable, choppy menus | Non-DOS version. Menus and loading screens choppy, but gameplay itself is smooth. |
| **DOOM (2016)** | Vulkan | Smooth, maxed, 5120x1440 | id Tech 6, native Vulkan renderer. Incredible performance. Confirms id Tech Vulkan works on Spark (id Tech 7/Doom Eternal also works). |
| **Esoteric Ebb** | DX11 | Smooth, maxed settings | Unity 6 (IL2CPP) via DXVK. No issues. |
| **Data Center Demo** | DX11 | Smooth, maxed settings | No issues. |
| **Control** | DX12 | Smooth, near-max, 5120x1440 | Northlight Engine via VKD3D-Proton. Ray tracing on (medium — higher tanks FPS). DX12 auto-enabled with RT. Another DX12+RT title working via VKD3D-Proton alongside Witcher 3 and Oblivion Remastered. |
| **Death Stranding: Director's Cut** | DX12 | Smooth, maxed settings, DLSS on | Decima Engine via VKD3D-Proton. Max resolution the game supports (doesn't support full 5120x1440 ultrawide). All settings maxed with DLSS enabled. |
| **CS2D** | DX/OpenGL | Smooth | 2D top-down game. No issues. |
| **Counter-Strike 2** | DX11 | Smooth, maxed, 5120x1440 | Source 2 engine via DXVK. Native Linux build doesn't work (Steam Linux Runtime/Sniper), requires Proton 10. No issues. |
| **Counter-Strike: Source** | DX9 | Smooth, maxed, 5120x1440 | Source engine via DXVK. Gameplay excellent. Video stress test crashes to desktop (silent exit), but actual gameplay is stable and smooth. |
| **Crab Champions** | DX11 | Smooth, maxed, 5120x1440 | UE4 via DXVK. Flawless at full ultrawide. |
| **Crysis 2: Game of the Year** | DX11 | Smooth visually, maxed, 5120x1440 | CryEngine 3 via DXVK. Renders great at full ultrawide, snappy menus. Audio is choppy and desynchronizes. **TODO:** Investigate audio issue. |
| **Crysis Warhead** | DX10 | Smooth, maxed, 1920x1080 | CryEngine 1 via DXVK. Much smoother than original Crysis despite same engine. Max native resolution 1920x1080. |
| **Crysis** | DX10 | Choppy, maxed, 1920x1080 | CryEngine 1 via DXVK. Runs but inconsistent FPS — smooth in some areas, choppy in others (especially water). CPU-heavy engine + translation overhead likely the bottleneck. **TODO:** Retest at 5120x1440 ultrawide. |
| **Cyberpunk 2077** | DX12 | 175+ FPS (DLSS 4 MFG, path tracing, 3840x1080) | ~50 FPS without DLSS. Launch options: `PROTON_ENABLE_NGX_UPDATER=1 PROTON_ENABLE_NVAPI=1 %command%`. NGX updater pulls DLSS 4 MFG from driver 580 automatically. |
| **Far Cry 2** | DX10 | Playable, choppy at max | Dunia Engine via DXVK. DX10 smoother than DX9. Reducing physics settings from Very High to High helps. **TODO:** Retest to find optimal settings balance. |
| **Golf with your Friends** | DX11 | 100+ FPS, maxed settings | DX11 via DXVK. No launch options needed. |
| **Hexen: Beyond Heretic** | DOS | Smooth | Classic DOS version. No issues. |
| **Heretic: Shadow of the Serpent Riders** | DOS | Smooth | Classic DOS version. No issues. |
| **Heretic + Hexen** (remastered) | KEX | Smooth | KEX remaster (SDL3). Both Heretic and Hexen from the same launcher. No issues. |
| **Half-Life** | OpenGL | Smooth, maxed, 5120x1440 | GoldSrc engine via DXVK. No issues. |
| **Half-Life 2** | DX9 | Smooth, maxed, 5120x1440 — **on Proton 10** | Source engine via DXVK. No issues on Proton 10.0-4b. **Notably worse on Proton 11.0-2c** — choppy and inconsistent even with warm caches; see [Proton 11 regression](#proton-11-regression-on-half-life-2-2026-09-05). Use Proton 10 for this title. |
| **Half-Life 2: Episode One** | DX9 | Smooth, maxed, 5120x1440 | Source engine via DXVK. No issues. |
| **Half-Life 2: Episode Two** | DX9 | Smooth, maxed, 5120x1440 | Source engine via DXVK. No issues. |
| **Half-Life 2: Lost Coast** | DX9 | Smooth, maxed, 5120x1440 | Source engine via DXVK. No issues. |
| **Half-Life: Source Deathmatch** | DX9 | Smooth, 1920x1080 windowed | Source engine via DXVK. Fullscreen at 5120x1440 causes main-loop stall and cross-thread pipe deadlock, freezing Gnome session. Launch options: `%command% -windowed -noborder -w 1920 -h 1080 -threads 1`. |
| **Hellpoint** | DX11 | Smooth, maxed, 5120x1440 | Unity engine via DXVK. No issues. |
| **Just Cause 3** | DX11 | Smooth, maxed, 5120x1440 | Avalanche engine via DXVK. No issues. |
| **Left 4 Dead** | DX9 | Playable, 25-30 FPS, 5120x1440 | Source engine via DXVK. Maxed settings but low FPS — similar to UT2004, older CPU-heavy engines suffer under translation. **TODO:** Retest with lower settings to find optimal balance. |
| **Lord of the Rings Online** | DX11 | Smooth, maxed out | DX11 via DXVK. Launcher patches from game servers fine. No launch options needed. |
| **Lost Planet: Extreme Condition** | DX10 | Smooth, maxed settings | DX10 via DXVK. No issues. |
| **Master Levels for DOOM II** | DOS | Smooth | Launches in MS-DOS emulation. Plays very well. |
| **Mafia II: Definitive Edition** | DX11 | Smooth, maxed settings | DX11 via DXVK. High FPS, no issues. |
| **Painkiller: Black Edition** | DX9 | Smooth, maxed (640x480) | Must use 640x480 — higher resolutions render in a tiny portion of the window. Changing resolution in-game crashes to desktop. Other settings maxed, runs well. |
| **Quake 2** (remaster) | Vulkan | Smooth, maxed, 5120x1440 | KEX engine remaster, Vulkan renderer. No issues. |
| **Quake III Arena** | OpenGL | Smooth, maxed, 1600x1024 | id Tech 3 engine. Limited resolution options (r_mode 11 max). No issues otherwise. |
| **Quake II RTX** | Vulkan (RT) | Smooth, maxed settings | Full path-traced ray tracing via Vulkan. Works perfectly — id Tech Vulkan + RT extensions all thunked correctly. |
| **RoboCop: Rogue City** | DX12 | Smooth, 5120x1440 w/ DLSS+FG | UE5 via VKD3D-Proton. Requires DLSS and Frame Generation for smooth performance at full ultrawide. Another DX12+DLSS UE5 title working alongside Oblivion Remastered. |
| **RV There Yet?** | DX11 | Smooth, maxed settings | UE4 via DXVK. No issues. |
| **PEAK** | Vulkan | Smooth when stable, maxed settings | Native Vulkan (Unity). Frequent crashes to desktop and server disconnects — also observed on Windows machines in the same session. Game-wide stability issues, not Spark-specific. **TODO:** Retest with DX11/DX12 renderer — may be more stable via DXVK/VKD3D. |
| **Oblivion Remastered** | DX12 | 100+ FPS, near-max, ultrawide | UE5 via VKD3D-Proton. Frame Generation available and working. Stunning at max settings. |
| **S.T.A.L.K.E.R.: Call of Pripyat** | DX9 | Smooth, 1280x1024 | R2.5 renderer (High preset). Most polished X-Ray engine build, runs well. |
| **S.T.A.L.K.E.R.: Clear Sky** | DX9 | Choppy, playable indoors | Original X-Ray engine. R2 renderer (High preset, 1280x1024) loads faster than R3 but chugs outdoors. 45s framerate stabilization after load. **Use Enhanced Edition instead.** |
| **S.T.A.L.K.E.R.: Call of Prypiat - Enhanced Edition** | DX11 | Smooth, high FPS | DLSS Max Performance. Same cutscene rendering bug as other EEs. Ran on Proton Hotfix. |
| **S.T.A.L.K.E.R.: Clear Sky - Enhanced Edition** | DX11 | Smooth, high FPS | DLSS Max Performance. Known issues: fire particle texture glitches; cutscenes render as bright yellow rectangles with black checker pattern (audio plays, Escape to skip). Enhanced Editions are the way to go over original X-Ray engine. |
| **S.T.A.L.K.E.R.: Shadow of Chernobyl** | DX9 | Smooth, solid FPS | Original X-Ray engine, but runs much better than Clear Sky. R2 renderer (High preset, 1280x1024), fluid movement. SoC's X-Ray build is lighter than CS's. |
| **S.T.A.L.K.E.R.: Shadow of Chornobyl - Enhanced Edition** | DX11 | Smooth, high FPS, ultrawide | DLSS Max Performance. Same cutscene rendering bug as other EEs (yellow rectangles, Escape to skip). Gameplay smooth, looks great at full ultrawide. Enhanced Editions recommended over originals. |
| **Sekiro: Shadows Die Twice** | DX11 | Smooth, maxed out | DX11 via DXVK. No launch options needed. |
| **Shadow of the Tomb Raider** | DX12 | Smooth, maxed settings | **Do not use native Linux port** — Feral's Vulkan renderer is ~1 FPS under FEX. Force Proton 10.0 (DX12 → VKD3D-Proton). Missing dialogue fix: change Steam language to French, download voice pack, launch, switch voice back to English in-game. |
| **Star Wars: The Old Republic** | DX9 | Smooth, maxed, 5120x1440, 120 FPS | HeroEngine via DXVK. First launch takes 10+ minutes compiling Vulkan shaders. No issues after that. |
| **Strange Brigade** | Vulkan | Smooth, maxed, 5120x1440 | Asura Engine, native Vulkan renderer. DX12 mode crashes to desktop (silent exit). Vulkan mode runs perfectly. |
| **Supermarket Together** | DX11 | Smooth, maxed, 5120x1440 | Unity engine via DXVK. No issues. |
| **Space Engineers** | DX11 | Smooth initially, unstable at max | DX11 via DXVK. Runs well at full ultrawide with high settings. "Photo" quality preset causes grinding halt after a few minutes (had to Alt+F4). **TODO:** Retest with High preset instead of Photo/Extreme to find stable ceiling. |
| **Sledding Game Demo** | DX11 | Smooth, maxed, 300 Hz | Online multiplayer tested. No issues. |
| **Thomas & Friends: Wonders of Sodor** | DX11 | Smooth, maxed, 5120x1440 | No launch options or Proton changes needed. No issues. |
| **The Witcher 3** (next-gen) | DX12 | Gorgeous, near-max | RT + DLSS Quality + Frame Gen via VKD3D-Proton. See launch options below. |
| **Unreal Tournament 2004** | DX9 | Playable, maxed settings | DX9 via DXVK. Lower FPS than expected for a 2004 title — likely FEX translation overhead on the old engine's CPU-heavy code paths. |

**Witcher 3 Next-Gen DX12 launch options (RT + DLSS Frame Gen):**
```
PROTON_ENABLE_NVAPI=1 PROTON_ENABLE_NGX_UPDATER=1 PROTON_HIDE_NVIDIA_GPU=0 DXVK_NVAPI_DRS_NGX_DLSS_FG_OVERRIDE=on %command% --launcher-skip
```
Stable max settings: RT on (GI, AO, shadows, radiance), DLSS Quality + Frame Generation, HairWorks=1 (Geralt only), SSR on, GPU cloth sim on, FPS uncapped. HairWorks=2 and increased draw distances crash.

### Community-Reported Working

Games reported working on DGX Spark or GB10-based systems by other users. Not personally verified by AGB — your mileage may vary.

| Game | Performance | Source |
|------|------------|--------|
| **Brotato** | Runs perfectly | [marsprite](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719) |
| **Clair Obscur: Expedition 33** | Playable | [Canonical / Mitchell Augustin](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719) |
| **Counter-Strike 2** | Smooth, multi-hour sessions | [Canonical / Mitchell Augustin](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719) |
| **Cyberpunk 2077** | 70.5 FPS (RT Low + DLSS 4 SR, 1080p) | [ComputerBase](https://www.computerbase.de/artikel/pc-systeme/nvidia-dgx-spark-asus-ascent-gx10-test.94895/seite-4) |
| **Cyberpunk 2077** | Smooth | [Level1Techs / Wendell](https://forum.level1techs.com/t/nvidia-spark-gb10-msi-edgexpert-running-steam-games-cyberpunk-2077-doom-eternal-and-more-quickie-how-to/240557) |
| **Doom Eternal** | Smooth | [Level1Techs / Wendell](https://forum.level1techs.com/t/nvidia-spark-gb10-msi-edgexpert-running-steam-games-cyberpunk-2077-doom-eternal-and-more-quickie-how-to/240557) |
| **Dota 2** | Smooth | [Canonical / Mitchell Augustin](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719) |
| **Dunecrawl** | Smooth | [marsprite](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719) |
| **Factorio** | Runs perfectly | [marsprite](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719) |
| **Garry's Mod** | Smooth | [Canonical / Mitchell Augustin](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719) |
| **Golf with your Friends** | 100+ FPS | [Canonical / Mitchell Augustin](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719) |
| **Half-Life 2** | Smooth | [Canonical / Mitchell Augustin](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719) |
| **Hollow Knight: Silksong** | Very smooth | [Canonical / Mitchell Augustin](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719) |
| **HunterXHunter** | Smooth | [marsprite](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719) |
| **Lonely Mountains: Snow Riders** | Smooth | [Canonical / Mitchell Augustin](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719) |
| **Marvel Cosmic Invasion** | No notable issues | [Canonical / Mitchell Augustin](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719) |
| **Outer Wilds** | Smooth, 20+ min sessions | [Canonical / Mitchell Augustin](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719) |
| **PEAK** | Stable | [Canonical / Mitchell Augustin](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719) |
| **Portal 2** | Smooth | [Canonical / Mitchell Augustin](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719) |
| **Returnal** | Smooth gameplay (opening videos slow) | [marsprite](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719) |
| **Satisfactory** | Very smooth | [marsprite](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719) |
| **Shadow of the Tomb Raider** | 108 FPS | [ComputerBase](https://www.computerbase.de/artikel/pc-systeme/nvidia-dgx-spark-asus-ascent-gx10-test.94895/seite-4) |
| **Soul Calibur VI** | Runs great | [marsprite](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719) |
| **Vampire Survivors** | Runs great | [marsprite](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719) |

Console emulation also reported working: Skate 3 (PS3 via RPCS3) at 60 FPS, Forza Motorsport (Xbox via Xemu) at 30 FPS @ 1080p — [ETA Prime / HotHardware](https://hothardware.com/news/dgx-spark-gaming-tests).

### Likely to Work (DLSS 4 MFG + Proton Gold/Platinum, unconfirmed on Spark)

| Game | Why It Would Impress |
|------|---------------------|
| **Alan Wake 2** | Arguably the best-looking game ever made. Full path tracing. Proton Gold. |
| ~~Black Myth: Wukong~~ | Crashes — see Known Issues below. |
| **FINAL FANTASY XVI** | Spectacular visual effects. |
| **God of War Ragnarok** | Sony's flagship visual showcase on PC. |
| ~~Half-Life 2 RTX~~ | Crashes — see Known Issues below. |
| **Hogwarts Legacy** | Beautiful open world with RT reflections. Proton Gold. |
| **Indiana Jones and the Great Circle** | id Tech engine, DLSS 4 support. |
| **S.T.A.L.K.E.R. 2** | Unreal Engine 5, atmospheric visuals. |
| **SILENT HILL 2 Remake** | Unreal Engine 5, atmospheric horror. |

> ### :warning: CORRECTION (2026-09-07): the `vkGetPhysicalDeviceDescriptorSizeEXT` signature was wrong
>
> This log spent months attributing No Man's Sky, Halo Infinite and Elden Ring to a
> `VK_EXT_descriptor_buffer` thunk gap in FEX, on the strength of one log line:
> `vkGetInstanceProcAddr: Unknown Vulkan function ...: vkGetPhysicalDeviceDescriptorSizeEXT`.
> **Every clause of that diagnosis is false.** Verified on this box:
>
> | Check | Command | Result |
> |---|---|---|
> | The line appears in a game that **works** | `grep -c DescriptorSizeEXT ~/steam-1091500.log` | **16** — Cyberpunk 2077, which runs fine |
> | And in one that works **excellently** | `grep -c DescriptorSizeEXT ~/steam-242980.log` | **4** — Daikatana |
> | The driver *does* expose the blamed extension | `vulkaninfo \| grep descriptor_buffer` | `VK_EXT_descriptor_buffer : extension revision 1` |
> | The function is not even part of it | `grep -c vkGetPhysicalDeviceDescriptorSizeEXT vulkan_core.h` (v282) | **0** — it belongs to a *later* extension the driver does not expose |
>
> The message is the Vulkan loader probing every function name it knows; `nullptr` is the
> **correct** answer for an extension nobody implements, and FEX prints the line unconditionally
> on any table miss. It is benign, and it is emitted by working games.
>
> **No Man's Sky, Halo Infinite and Elden Ring therefore have no diagnosis at all.** Do not
> substitute a fresh guess. The next step is vkd3d-proton's own documented recipe — set
> `PROTON_LOG=1 VKD3D_CONFIG=vk_debug VKD3D_DEBUG=warn VK_INSTANCE_LAYERS=VK_LAYER_KHRONOS_validation`
> in the Steam launch options (they must go there: `game-run.sh` uses `steam -applaunch`, an IPC
> handoff, so exporting them in the calling shell never reaches the game) and read the real error.
>
> This is the same failure as the "3,983 evaluates" error: a real log line, read as evidence for
> something it does not measure, **never once controlled against a working title**. One `grep`
> against Cyberpunk's log would have caught it at any point.

### Known Issues

| Game | Issue |
|------|-------|
| **Black Myth: Wukong** | DX12-only (UE5). Crashes ~50s in during level load. Root cause: game ships AMD-optimized compute shaders that hard-require `WaveSize(64)` (AMD wavefront width) with no Wave32 fallback. NVIDIA GPUs (including GB10) only support Wave32 (subgroup size 32). VKD3D-Proton correctly rejects the pipeline: `Required WaveSize range [64, 64], but supported range is [32, 32]`. Not an ARM/FEX issue — would fail on any NVIDIA GPU via VKD3D-Proton. Descriptor_buffer thunk gap (original diagnosis) was a red herring. Needs Game Science to add Wave32 shader permutations, or a VKD3D-Proton workaround to emulate Wave64 on Wave32 hardware. |
| **Elden Ring** | DX12-only. EasyAntiCheat loading screen, then crash. **Root cause UNKNOWN** — the previous `VK_EXT_descriptor_buffer` attribution was refuted 2026-09-07 (see correction above). Undiagnosed. |
| **Half-Life 2 RTX** | RTX Remix bridge incompatible with ARM64 translation. **FEX-Emu:** access violation (0xc0000005) in NvRemixBridge.exe during `CreateDevice`. **Box64:** gets further — device creates successfully and draw calls flow, but deadlocks on Present semaphore (cross-process sync failure between 32-bit client and 64-bit server). Root cause: RTX Remix's dual-process shared-memory IPC architecture breaks under x86→ARM64 translation. Regular Half-Life 2 works fine. |
| **Halo Infinite** | DX12-only. Crashes at launch on both Proton 10.0 and Experimental. **Root cause UNKNOWN** — the `vkGetPhysicalDeviceDescriptorSizeEXT` attribution was refuted 2026-09-07 (see correction above); that line is emitted by working games. Undiagnosed. |
| **No Man's Sky** | Crashes ~16 s into launch, never renders a frame. `-force d3d11` does not help. Tested on Proton 10.0 and Experimental. **Root cause UNKNOWN** — the `vkGetPhysicalDeviceDescriptorSizeEXT` attribution was refuted 2026-09-07 (see correction above). Best next step: `PROTON_LOG=1 VKD3D_CONFIG=vk_debug VKD3D_DEBUG=warn VK_INSTANCE_LAYERS=VK_LAYER_KHRONOS_validation` in the launch options. |
| **NBA 2K27** | DX12. Never reaches the game — EasyAntiCheat fails at launch with `Launcher finished with: 210, 'Unexpected error. (#1)'`. **Not the usual "dev never enabled Linux EAC" wall:** the bootstrapper correctly reports `System name: 'linux64'`, fetches the Linux EAC module from Epic's CDN (HTTP 200, 9,622,837 bytes), then dies 32 s into `Starting Wine module mapping, Wine version: 11.0`. The `.so` is downloaded at runtime, so it never appears in the game directory. Exact cause unattributed — anti-tamper detecting FEX's JIT is the most likely of several candidates, and since rewriting every instruction is what FEX does and detecting rewritten code is what EAC does, treat this as **probably permanent**. Owned here solely as the only legal source of `nvngx_dlssnr.dll`; the DLSS 5 work does not need the game to run. **NEW 2026-09-07 — an untried, publisher-supplied route.** `tools/appinfo.py` shows the title ships **three** launch entries, and entry `[3]` is `NBA2K27.exe`, `type option1`, described by 2K themselves as *"NBA 2K27 without EAC (offline only)"*. The 107 GB is already on disk and this has never been attempted. `tools/game-run.sh` now takes `LAUNCH_OPTION=` for exactly this: `LAUNCH_OPTION=option1 tools/game-run.sh 4356430`. **Caveat:** selecting a launch entry via `steam://launch/<appid>/option1` is undocumented and may be ignored in favour of the default — check which `.exe` actually starts, and fall back to `LAUNCH_OPTION=dialog` for Steam's chooser. Either way this moves the entry off "probably permanent" and onto a named, testable stage. |
| **The Legend of Khiimori Demo** | .NET 9 WPF application (system check tool, not a game). Hangs indefinitely on launch — WPF/PresentationCore initialization never completes. Wine's WPF support is fundamentally incomplete; not a FEX-specific issue. |
| **Final Doom** | Launches but doesn't load into gameplay — hangs at title screen. Multiple launch options available but not yet iterated through. |
| **Far Cry 3 / Blood Dragon / 4 / 5 / Primal / New Dawn / 6** | Ubisoft Connect launcher crashes with unrecoverable error. Tested on Proton 10.0 and Experimental, online and offline mode. FC3 and Blood Dragon confirmed; remaining titles expected identical. Direct-launching Blood Dragon's `fc3_blooddragon_d3d11.exe` bypasses the launcher and the DX11 renderer works — game runs, but forced online server check blocks gameplay progression, resolution defaults wrong, and audio loops during Bink sequences. The game engine (Dunia) is compatible; Ubisoft Connect is the blocker. |
| **Far Cry** | DX9 (CryEngine 1, 2004). Launches but nearly unplayable. ~10 minute map load times. Menus smooth, HUD renders, audio and movement work, but 3D playfield is entirely black — no world geometry or textures visible. Same engine family as Crysis (which was choppy but at least rendered). |
| **Burnout Paradise: The Ultimate Box** | DX9. Refuses to launch — error dialog: "This machine does not support the SSE2 Command Set." **Corrected 2026-09-07:** FEX *does* advertise SSE2 — `FEXBash -c 'grep ^flags /proc/cpuinfo'` lists `sse2`, so "doesn't detect SSE2" is not the mechanism. It does **not** advertise `de` or `pse` (CPUID leaf 1 EDX bits 2 and 3), a plausible candidate for a check that tests more than the SSE2 bit — **unverified**, and the game is not currently installed. |
| **DOOM 3** | 32-bit x86 OpenGL (id Tech 4). Launches, initializes OpenGL (ARB2 renderer), loads to menu, crashes on map load. x87 FPU stack corruption — NaN/INF values, engine's FPU state check fails: `the FPU stack is not empty at the end of the frame`. 32-bit binary goes through BOX32 mode. |
| **DOOM 3 BFG Edition** | **Corrected 2026-09-07: this build is `PE32 executable ... Intel 80386` — 32-BIT, not 64-bit as previously recorded here** (`file Doom3BFG.exe`). That matters: it was the title relied on to test whether the id Tech 4 failure is 32-bit-specific, and it cannot, because every id Tech 4 title installed here is 32-bit. The only 64-bit member of the extended family is **Skin Deep** (`PE32+ x86-64`, a dhewm3 fork), which inherits that role. OpenGL (id Tech 4 remaster). Same FPU stack check crash as DOOM 3 — engine validates x87 state every frame. FPU values are clean (all zeros) but engine still bails. GLSL `gl_FragColor` deprecation warnings are cosmetic, not the cause. id Tech 4's aggressive FPU validation is incompatible with FEX's x87 translation. id Tech 6+ (DOOM 2016, Eternal, Q2 RTX) all work fine — newer engines dropped x87 checks. |
| **Prey (2006)** | OpenGL ARB2 (id Tech 4 variant, Human Head), 32-bit. **PLAYABLE 2026-09-08 under Box64 with both local fixes** — past the intro cutscene into real gameplay, confirmed by a human at the keyboard. Needs (a) the four missing box32 libc wrappers, without which it dies in `steamclient_init`, and (b) a CD key, which Steam only writes when the title is launched from the Steam UI at least once. **Under FEX it never gets a GL context at all** (`SetPixelFormat failed` x2), so this title is the cleanest demonstration in this log that the TRANSLATOR is the variable, not the engine. **TODO:** mouse input behaves oddly, the same as Quake 4 — still unexplained. The hundreds of `c0000005` faults these runs log are a *separate, solved* Box64 bug (`NtCreateFile` collision returns `ERROR_NOACCESS` under box32; FEX and 64-bit are clean) — see `notes/box64-bug-3-ntcreatefile-collision.md`. They are handled by Wine, visible only under `+seh`, and are **not** the mouse cause; a DirectInput probe cleared that path too. |
| **Quake 4** | OpenGL ARB2 (id Tech 4), 32-bit. **PARTIALLY RESOLVED 2026-09-07 — see the correction above; this row is kept because the diagnosis it records is still the useful part.** Under **Box64** the game PLAYS: main menu, `game/airdefense1` loads, movement and weapons confirmed by a human (`evidence/runs/2210-20260907-223229/`). Under **FEX** it dies at `SetPixelFormat failed` x2 -> `Unable to initialize OpenGL`, never creating a GL context, and the x87 assertion never fires at all (`evidence/runs/2210-20260907-225230/`). The original frame-1 crash printed `CTRL=0000013f STAT=00000100 TAGS=0000ffc0` with all four IP/DP fields zero — but that run's log was overwritten before its runtime could be read, and `0xffc0` is **Box64's** signature tag-word bug, not FEX's. **TODO:** 104 recurring access violations at `ntdll.so + 0x71f0` (faulting address `0x7c`) begin at input init and run the whole session; the user reported mouse movement confined to a narrow region. |
| **Dark Souls: Prepare to Die Edition** | DX9 via DXVK. Crashes at launch — GStreamer deadlock in Wine's media pipeline during intro video playback. Log shows `Trying to join task from its thread would deadlock`. The infamously bad PC port uses Windows Media Foundation for videos, which Wine handles via GStreamer — the threading model breaks under FEX translation. |
| **Dark Souls III** | DX11 via DXVK. Launches and renders the intro cutscene, but crashes to desktop at the cutscene-to-gameplay transition every time. Crash occurs whether skipping or watching the cutscene, and with movie files removed entirely. No crash dump or Vulkan extension error — silent exit. Surprising given Sekiro (same studio, same API) works flawlessly. |
| **Red Dead Redemption 2** | Requires Proton Experimental (Proton 10.0 can't launch Rockstar Launcher). Gets to main menu on Vulkan renderer, but crashes with `EXCEPTION_FLT_INVALID_OPERATION` (0xc0000090) during world load — FPU translation issue under FEX. DX12 mode fails to get past the launcher. Freezes when changing graphics settings. Neither renderer is viable. |

> ### :warning: CORRECTION (2026-09-07): id Tech 4 was never tested per-JIT, and the two JITs disagree
>
> This log has recorded "all id Tech 4 is broken on the Spark" since the beginning, attributed to
> FEX's x87 emulation. Two separate errors underneath that:
>
> **1. Nothing ever recorded which translator ran a game.** `binfmt_misc` here registers **only
> Box64** for x86 ELF; FEX is not registered at all. A game launched from a shell is Box64. Steam's
> own process is FEX-hosted, so its children usually are FEX — but no run ever wrote it down, so
> every historical id Tech 4 result is of *unknown provenance*. `tools/game-run.sh` now records
> `runtime_actual`, read from `/proc/<pid>/exe`, into a `run.json` beside every run.
>
> **2. With everything else held constant, the two JITs give opposite results.** Same title, same
> Proton, same runtime container, same prefix, same `autoexec.cfg`, 2560x1440 — only `RUNTIME`
> differs:
>
> | | `runtime_actual` | Outcome | Artifacts |
> |---|---|---|---|
> | **Box64** | `Box64` | **Plays.** Main menu, `game/airdefense1` loads (16.3 s, 1635 images, 1130 models), autosave written, movement and weapons work — confirmed by a human at the keyboard | `runs/2210-20260907-223229/` |
> | **FEX** | `FEX` | **`SetPixelFormat failed` x2 → `Unable to initialize OpenGL`.** Never creates a GL context, never renders. `FPU fatals = 0` | `runs/2210-20260907-225230/` |
>
> So on this rig **Quake 4 — an id Tech 4 title — is playable**, and the thing that stops it under
> FEX is not the famous x87 assertion at all (it never fires) but WGL pixel-format selection.
>
> **Localised 2026-09-08** with a 130-line probe and no game at all ([`evidence/2026-09-08-setpixelformat-fex/`](evidence/2026-09-08-setpixelformat-fex/)): under FEX the driver enumerates all **320** pixel formats and `ChoosePixelFormat` returns 1 — identical to Box64 — but `SetPixelFormat` returns FALSE **while setting no error code**, and `wglCreateContext` then correctly reports `2000 ERROR_INVALID_PIXEL_FORMAT`. Box64 completes the same sequence and reports a real `GL 4.6.0 NVIDIA 580.173.02` context on `NVIDIA GB10/PCIe`. So it is not the driver, not the ICD, not format selection and not the X11 connection — it is `SetPixelFormat` itself, where winex11 binds a GLX config to the window.
>
> **What this does NOT establish.** The original crash that started this whole thread printed
> `TAGS=0000ffc0`, and `0xffc0` is *Box64's* signature tag-word bug (it writes the FSAVE tag word in
> stack-relative order where Intel specifies physical — see `tools/isa-probe/`, where FEX gets it
> right and Box64 does not). That run's log was overwritten before its runtime could be read, so it
> can no longer be attributed. Runs now archive their own logs precisely so this cannot recur.
>
> **The engine matrix (2 ✅ / 3 ✅ / 4 ❌ / 6+ ✅) is therefore not safe to state as a fact about
> the family.** It was measured without knowing the runtime, and at least one member plays.

#### `steamclient_init` access violation — root-caused to Box64 (2026-09-08)

DOOM 3, Prey (2006) and Resurrection of Evil die under **Box64** with
`err:steamclient:steamclient_call Access violation in steamclient_init`, before the engine
reaches its own config parser. Under **FEX** the same titles get past it entirely. Every step
below was re-verified locally.

**The chain, end to end:**

1. **The executables are SteamStub-wrapped; Quake 4's is not.** `prey.exe`, `Doom3.exe` and
   `Rage.exe` each carry a `.bind` section with the entry point *inside it*
   (`EP=0x029923db` in `.bind` for Prey). `Quake4.exe` has no `.bind` and enters at `.text`.
   That stub loads `steamapps/common/Steam.dll` at runtime — it is not a static import.
   **This, not the appinfo DRM key, is the discriminator:** Prey and Quake 4 are *both*
   `legacykeyregistrationmethod=disk` and behave oppositely.
2. Proton's Wine hooks any `LoadLibrary` of `steamclient`/`steamclient64` and redirects it to
   builtin `lsteamclient.dll` (ValveSoftware/wine `53ba023e`).
3. For a **32-bit** process, `lsteamclient`'s unix half is a 32-bit ELF that is the only one in
   `i386-unix/` (with `vrclient.so`) needing **`libstdc++.so.6`**.
4. Box64's box32 32-bit libc wrapper table is **missing four symbols that i386 `libstdc++`
   imports**: `arc4random`, `strfromf128`, `strtof128` are absent from `src/wrapped32/`
   entirely, and `strtold` is commented out at `wrappedlibc_private.h:1754` (`//GO(strtold, DEpp)`).
   All four are present and active in the 64-bit table. `strtold_l` *is* wrapped, which is why
   exactly four symbols fail and not five.
5. Wine `dlopen`s unix halves `RTLD_NOW`; a missing non-weak `R_386_JMP_SLOT` under bind-now is
   fatal, so `dlopen` returns NULL and `__wine_unixlib_handle` stays 0.
6. At `ntdll.so + 0x465d6` the dispatcher executes `call dword ptr [eax+edx*4]` with
   **`eax=00000000`, `edx=00000000`** — exactly what the fault dump shows.

**Evidence:** [`evidence/2026-09-08-steamclient-init-box64/`](evidence/2026-09-08-steamclient-init-box64/) — including `verify.sh`, which re-runs all 16 checks (16/16 pass as of 2026-09-08) and is written so each one *can* fail. **Observed in that run's Proton log:** 2× each of
`Symbol {arc4random,strfromf128,strtof128,strtold} not found, cannot apply R_386_JMP_SLOT`
→ `Error: relocating Plt symbols in elf libstdc++.so.6` → one `steamclient_init` AV.
The FEX run of the same title: **zero of each**.

**This is an ARM64 translation bug, not a Proton or Wine bug**, and it is narrow: four entries
in one table in Box64 v0.4.4 (`2f130fab1`). It should be filable upstream with the reproducer
above. Any 32-bit Steam title whose unix-side helper pulls in `libstdc++` is affected, which is
a much larger set than id Tech 4.

**FIX VERIFIED 2026-09-08.** `tools/build-box64-symfix.sh` adds the four wrappers; with the
built binary swapped into `/usr/local/bin/box64` (md5-confirmed in place first, because that is
the only path `binfmt_misc` uses inside the container) and Prey re-run:

| | symbol errors | `libstdc++` Plt failures | `steamclient_init` AV |
|---|---|---|---|
| **stock box64** | 9 | 2 | **1** |
| **patched box64** | **1** | **0** | **0** |

The one remaining error is `closefrom` in `libgpg-error`, a different library and unrelated to
this chain. All four target symbols resolve, `dlopen` of the 32-bit `lsteamclient.so` succeeds,
and the access violation is gone. **Four entries in one table.** Worth filing upstream.

An earlier attempt passing the binary via `BOX64_BIN` showed *unchanged* errors and would have
been easy to mis-file as a refutation — it tested nothing, because `BOX64_BIN` only affects the
first process (`reaper`) while everything after it goes through `binfmt_misc` to the stock
build. That near-miss is recorded in [`docs/OPEN-QUESTIONS.md`](docs/OPEN-QUESTIONS.md).

**This unblocks the DRM layer, not necessarily the game.** Prey still did not reach its engine
config within a 150 s run under the patched build; a longer run is needed to see whether
SteamStub decryption simply takes longer than that under translation.

**RAGE (9200) is the live test of the scope claim** — 32-bit, `.bind` with EP inside it, but
*no* legacy-DRM keys and it statically imports `steam_api.dll`. Until it is run, treat
"EP in `.bind` ⇒ loads `Steam.dll`" as scoped to the 2004-2009 id titles.

#### Box64 bug 2: the FSAVE/FNSTENV tag word is written stack-relative (2026-09-08)

> ### :warning: CORRECTION (2026-09-08): this bug is real, but it does NOT explain either game
>
> The rotation bug below is genuine and the fix is verified — stock Box64 reports `0xffc0` where
> the SDM requires `0x03ff`, and the patched build reports `0x03ff`. That stands.
>
> **What was wrong was claiming it caused the id Tech 4 crashes.** The "exact match" arithmetic
> computed the tag word for *N* pushes at the `TOP` that *N* pushes implies, matched the observed
> tag word, and never checked the observed `TOP` — which contradicts it. **Both games report
> `TOP = 0`**, and at `TOP = 0` the rotation is a no-op:
>
> | | TAGS | TOP | after the fix | live registers |
> |---|---|---|---|---|
> | Quake 4 | `0xffc0` | **0** | `0xffc0` (unchanged) | 3 |
> | Prey | `0xc000` | **0** | `0xc000` (unchanged) | 7 |
>
> So the corrected tag word is still non-empty and the assertion still fires — which is exactly
> what happened when Prey was re-run with the fixed binary in place (`md5 89cd9de8…` confirmed on
> the live process, so the container did *not* bypass the swap).
>
> **What this means:** these are **genuine stranded x87 values**, not a mis-rendered field. Three
> for Quake 4, seven for Prey, with `TOP=0` in both. `tools/probes/x87/leak.c` exercises 16
> classic translator leak patterns (`FPTAN`, `FSINCOS`, `FPREM`, `FISTP` overflow, 9-push
> overflow, `FFREE`+`FINCSTP`, …) and **all 16 pass under both runtimes**, so it is not one of
> those either. The cause is open.
>
> A striking numerical coincidence was accepted without checking the one field that would have
> falsified it. That is the same failure as the `descriptor_buffer` signature and the
> "3,983 evaluates" counter, and it is why the probe now covers the 7-push case permanently.

**A real Box64 bug, found by `tools/isa-probe.sh` and fixed — but see the correction above for
what it does and does not explain.**

`src/emu/x87emu_private.h` keeps `emu->fpu_tags` as a shift register indexed by **stack
position** — push does `fpu_tags <<= 2`, pop does `>>= 2`. That is fine internally.
`fpu_savenv()` then writes it straight out, but Intel SDM vol.1 8.1.7 defines the tag word as
indexed by **physical register** R0–R7, with `TOP` naming which physical register is ST0. So the
right *number* of live registers is reported in the wrong *slots*.

Almost nothing reads that field, which is why it survived. id Tech 4 reads it and nothing else:

```
Sys_FPU_StackIsEmpty():  fnstenv ; eax = [env+8] ; eax ^= 0xFFFF ; jz empty
```

Observed here, both exactly `rol16(fpu_tags, 2*TOP)`:

| Game | got | hardware | state |
|---|---|---|---|
| **Prey 2006** — reached gameplay (`Regenerated world`, 2560x1440) then died | `TAGS=0xc000`, `CTRL=0x037f` | `0x0003` | 7 pushes, TOP=1 |
| **Quake 4** — died on frame 1 | `TAGS=0xffc0` | `0x03ff` | 3 pushes, TOP=5 |

**Fix** — rotate before writing, in `fpu_savenv()`:

```c
uint16_t phys_tags = emu->fpu_tags;
int rot = (emu->top & 7) * 2;
if (rot) phys_tags = (phys_tags << rot) | (phys_tags >> (16 - rot));
```

An all-empty tag word is `0xffff`, and rotating `0xffff` by any amount is still `0xffff`, so a
genuinely empty stack cannot regress. Verified by `tools/isa-probe.sh`: `TAG3` goes
`0xffc0` → `0x03ff` while `TAG0`, `TAGB`, `TOP3` and `CWD0` are unchanged.
Evidence: [`evidence/2026-09-08-box64-x87-tagword/`](evidence/2026-09-08-box64-x87-tagword/).

**Attribution of the original Quake 4 crash remains open.** Its tag word had a shape consistent
with this bug, but shape is not attribution, and the `TOP=0` reading rules this bug out as the
cause. That log was overwritten before its runtime could be read, so it stays unattributed.

**Two Box64 bugs from this stack, both filable:** the four missing box32 libc wrappers
(`steamclient_init`) and this. Neither is FEX's, and FEX gets the tag word right.

#### The id Tech 4 x87 failure, measured (2026-09-07)

Quake 4 was installed specifically to read the diagnostic id Tech 4 prints one line before it
dies, which this log had never done. It worked. What followed killed three of this session's own
hypotheses, so the negative results are recorded alongside the positive ones.

**What Quake 4 reported** (`tools/game-run.sh 2210`, Proton Experimental, host `/usr/bin/FEX`):

```
CTRL = 0000013f   STAT = 00000100   TAGS = 0000ffc0
INOF = INSE = OPOF = OPSE = 00000000
num values on stack = 0      Top of stack pointer = 0
Fatal Error: idCommon::Frame: the FPU stack is not empty at the end of the frame
```

**Hypothesis 1 — "FEX fabricates the tag word." REFUTED.** Three freestanding probes were written
in x86 assembly (`tools/fex-tests/x87-tagword64.S`, `x87-tagword32.S`,
`x87-fxsave-roundtrip32.S`) and built with the x86 binutils inside FEX's own RootFS, so no game,
Wine, GPU or compiler is in the picture. Correct answers are fixed by the Intel SDM, not by
opinion. FEX passes all of them:

| Probe | Expected | FEX |
|---|---|---|
| 64-bit `fnstenv`, empty / 3 pushes / push-pop | `ffff` / `03ff` TOP=5 / `ffff` | all correct |
| 32-bit `fnstenv` (Quake 4's actual mode) | same | all correct |
| 32-bit `FXSAVE` -> `FXRSTOR` -> `fnstenv` | abridged `e0` -> full `03ff` | correct |

That last row matters most: `FXSAVE` stores an abridged 8-bit tag and `FNSTENV` a full 16-bit one,
and rebuilding the second from the first is the classic place this breaks. FEX gets it right.

**Hypothesis 2 — "Wine's 32<->64-bit CONTEXT conversion corrupts it." PARTLY CONFIRMED, and it is
not what kills Quake 4.** A 32-bit Windows PE (`tools/fex-tests/x87-wine-context32.c`, built with
the new `MINGW_ARCH=i686` mode of `setup-mingw.sh`) was run under Proton's own Wine:

| Scenario | Correct | FEX | Box32 |
|---|---|---|---|
| empty, no Win32 call | `ffff` TOP=0 | OK | OK |
| 3 pushes, no Win32 call | `03ff` TOP=5 | OK | **`ffc0`** |
| 3 pushes + `Sleep()` | `03ff` TOP=5 | OK | `ffc0` |
| **empty** + `Sleep()` | `ffff` TOP=0 | OK | OK |
| 3 pushes + `OutputDebugStringA` | `03ff` TOP=5 | OK | — |
| 3 pushes + VEH `CONTINUE_EXECUTION` | `03ff` TOP=5 | **CW=`0000`, all wiped** | TW=`0000`, all 8 Valid |

Two real and separate translator bugs, worth reporting upstream:

- **Box32 emits the FSAVE tag word in stack-relative order instead of physical order.** Three
  pushes leave physical R5/R6/R7 occupied at TOP=5 (`0x03ff`); Box32 reports them at slots 0/1/2
  (`0xffc0`). No Win32 call is needed. That `0xffc0` is *numerically identical* to what Quake 4
  saw, and re-indexing `0x03ff` stack-relative reproduces it exactly.
- **FEX zeroes the entire x87 control/status/tag state when a vectored handler returns
  `EXCEPTION_CONTINUE_EXECUTION`.** `CW=0x0000` cannot occur on real hardware; `finit` gives
  `0x037f`. Quake 4's impossible `CW=0x013f` is the same *class* of corruption.

Because the two JITs give **different** wrong answers to the identical Wine operation, this cannot
be Wine's C code alone — the translator's context save/restore is implicated. (Two implementations
failing *identically* would have meant the test was wrong; that rule is why both were run.)

**Hypothesis 3 — "the 828 `OutputDebugString` exceptions are the trigger." REFUTED.** A
`WINEDEBUG=+seh` trace of Quake 4 shows 828 `DBG_PRINTEXCEPTION_C` dispatches on one thread during
startup, which looked decisive. But the probe handles that exact call correctly under FEX, with
and without values on the stack — and a `+seh` trace of the probe confirms the exceptions really
were dispatched, so the scenario measured what it claimed to.

**Where this actually stands: the root cause is NOT identified.** The reproducible FEX bug needs
`AddVectoredExceptionHandler`, and `Quake4.exe` does not import it (it imports `GetThreadContext`,
`RtlUnwind`, `RaiseException`, `SetUnhandledExceptionFilter` — checked, not assumed). The Box32
tag-word bug has the right shape but Quake 4 ran under FEX, not Box32. So: two genuine bugs found,
neither yet shown to be *the* one.

**The open question, and the cheapest test of it.** The engine's own decoder says `num values on
stack = 0` and `TOP=0`; only the tag word disagrees. If the x87 stack is genuinely empty and merely
mis-tagged, then patching out the assertion is a complete fix. If three values really are stranded
each frame, a patched build will produce NaN geometry within seconds. One binary patch answers it,
and the failure mode is unmistakable either way. Not yet attempted.

**Method correction, and it is bigger than this test.** `binfmt_misc` on this box registers
**only Box64** for x86 ELF — FEX is not registered at all. Anything launched from a shell by path
runs under **Box64**; only `FEXBash`/`FEXInterpreter`, or a child of a process already inside FEX,
runs under FEX. Steam's `exe` is `/usr/bin/FEX`, so Steam and its games are genuinely FEX-hosted.
But any result in this log gathered by invoking an x86 binary directly from a shell was measuring
**Box64 while being recorded as FEX**. The `[BOX32]` banner in stderr is the only tell, and it was
nearly missed here.

Evidence: `~/dgx-gaming-work/evidence/2026-09-07-quake4-x87/`.


### Compatibility Test Plan

These games are selected to validate the hypothesis that DX11 games (via DXVK) work reliably on the ARM64/FEX stack, while native Vulkan and DX12 games are less reliable. **Note (2026-09-07):** the `VK_EXT_descriptor_buffer` mechanism this plan was originally built on has been refuted — the driver exposes that extension and working games emit the supposed error line. The plan's *shape* still holds; its stated cause does not. Doom Eternal (native Vulkan, confirmed working) suggests the issue is extension-specific, not all native Vulkan.

| # | Game | Graphics API | What It Tests | Expected | Result |
|---|------|-------------|---------------|----------|--------|
| 1 | **Shadow of the Tomb Raider** | DX11 + DX12 | Same game, two API paths. Best single test of the hypothesis. | DX11 works, DX12 crashes | **Native Linux Vulkan port: ~1 FPS** (Feral renderer unusable under FEX). **Proton DX12 → VKD3D-Proton: works great**, maxed settings. Missing dialogue fix: download French voice pack via Steam language switch, then revert in-game. |
| 2 | **Red Dead Redemption 2** | Vulkan native + DX12 | Native Vulkan without RTX Remix complexity. Tests if NMS crash is extension-specific. | Likely crashes (both modes) | **Confirmed crash.** Vulkan: reaches main menu, FPU exception (0xc0000090) on world load. DX12: can't get past Rockstar Launcher. Requires Proton Experimental (10.0 fails at launcher). |
| 3 | **The Witcher 3** (next-gen) | DX11 / DX12 RT | Classic DX11 vs next-gen DX12 RT mode. Another dual-API split test. | DX11 works, DX12 crashes | **Surprise:** DX12 works with RT + DLSS FG! DX11 crashes on cutscene skip (Bink video). HairWorks=2 crashes, HairWorks=1 stable. |
| 4 | **Halo Infinite** | DX12 only | Pure VKD3D-Proton, no DX11 fallback. | Crashes | **Confirmed.** `vkGetPhysicalDeviceDescriptorSizeEXT` unthunked. Crashes on both Proton 10.0 and Experimental. |
| 5 | **Sekiro: Shadows Die Twice** | DX11 only | Demanding DX11 positive control. | Works | **Confirmed.** Maxed out, no issues. |
| 6 | **Lord of the Rings Online** | DX9/DX11 | Oldest engine in the set (2007 MMO). Floor test for the DXVK path. | Works | **Confirmed.** Maxed out, no issues. |

### Installed — Not Yet Tested

#### id Tech 4 family — installed and armed 2026-09-07, awaiting a per-JIT run

All armed with `tools/idtech4-prep.sh` (flushed logging, console, real resolution). Test each with
`tools/ab-runtime.sh <appid> 150`, which runs both translators and records `runtime_actual`.
**The runtime matters more than the title here:** Quake 4 plays under Box64 and fails under FEX.

| Game | AppID | Bits | What it probes that nothing else does |
|---|---|---|---|
| **Skin Deep** | 301280 | **64-bit** | **The only 64-bit member of the family.** Every other id Tech 4 title installed here is 32-bit, so this is the sole test of whether the failures are 32-bit-specific. A dhewm3 fork (2025). |
| Quadrilateral Cowboy | 240440 | 32-bit | dhewm3 fork, **native Linux ELF** — no Wine in the path at all, straight to Box64. A completely different stack for the same engine lineage. |
| DOOM 3: BFG Edition | 208200 | 32-bit | The 2012 remaster. Previously recorded here as 64-bit; it is **not** (`file` says `PE32/Intel 80386`). Uses `.resources` rather than `.pk4`. |
| DOOM 3: Phobos | 3978420 | 32-bit | Standalone mod on id's engine. Check which engine binary it ships before drawing conclusions. |
| The Chronicles of Riddick: AoDA | 9860 | — | Starbreeze's heavily modified id Tech 4 — separates "id's shared engine code" from "id's build". |
| Wolfenstein (2009) | 10170 | 32-bit | Raven's id Tech 4 variant. Ships `SP/base` and `MP/base`; arm the SP tree. |
| BRINK | 22350 | — | Splash Damage's id Tech 4 derivative. |
| RAGE | 9200 | — | id Tech **5** — the missing rung between broken 4 and working 6+. When did id drop the per-frame FPU assertion? |
| DOOM 3 / RoE | 9050 / 9070 | 32-bit | Both currently blocked earlier than the engine: `Access violation in steamclient_init` via the legacy Steam DRM path. |
| Prey (2006) | 3970 | 32-bit | Same `steamclient_init` block under Box64; reaches its config under FEX and dies at `SetPixelFormat`. |

**Trap:** Steam lists two games called *Prey*. **3970** is the 2006 Human Head id Tech 4 title.
**480490** is Prey 2017 (Arkane, CryEngine) and is unrelated.


> **Which machine:** this is the **DGX Spark (4 TB)** library. The ZGX Nano test rig has a 1 TB disk
> and as of 2026-09-06 holds Half-Life 2 (+ Lost Coast, Episode One, Episode Two), Esoteric Ebb,
> **PEAK** (DX12 injection testbed) and **NBA 2K27** (the only legitimate source of
> `nvngx_dlssnr.dll`) — so anything else below has to be downloaded there first. Findings transfer between the
> two machines (identical GB10 SoC); *installed state does not*.

Games installed but not yet launched/tested. Grouped by expected compatibility based on graphics API. Sorted alphabetically within each group.

**Priority flags:** Games marked with :star: are high-priority — they test specific engine/API hypotheses or are particularly interesting showcase titles.

**Installed 2026-09-07 — 21 titles, engine and bitness verified on disk:**

*Batch A — 32-bit x86 through FEX.* Daikatana is currently the log's ONLY 32-bit data point, so
these either harden that result or break it. Run **Narvas first as the 32-bit DXVK health check**:
if it fails, the sitting's problem is the 32-bit path itself and every later result is uninterpretable.

| Game | API | Notes |
|------|-----|-------|
| :star: HROT | OpenGL | Custom Object Pascal/Delphi engine, **32-bit x86**. **Disassembly of `HROT.exe` measured here: 24,234 x87 ops vs 1,818 scalar-SSE (93% x87), and 24 live `fldcw` control-word writes.** The sharpest available probe of whether x87 under FEX is sound — i.e. whether the id Tech 4 failure really is id Tech 4's own assertion. (A research pass claimed "zero SSE"; that was **wrong** — disassembly refuted it. The conclusion survives, the evidence was overstated.) |
| :star: Sentience: The Android's Tale | ? | **32-bit x86**. Suspected Chromium/Electron — if so, this is 32-bit Chromium + V8 JIT *inside* FEX's JIT, which nothing here has tested, and it attacks this log's oldest open wound (Steam's own CEF under FEX). |
| :star: Buddy Simulator 1984 | DX11 | Unity, **32-bit x86**. Every prior Unity pass here is IL2CPP (AOT). This is the **Mono JIT** — runtime codegen and self-modifying-code invalidation on FEX's 32-bit path. |
| Narvas | DX11 | GameMaker, **32-bit x86**. The batch's health check, and it fills the GameMaker gap. |

*Batch B — native Linux x86-64: ELF → FEX with NO Wine/Proton/DXVK in the diagram.* Both were
installed as their **native** depots (verified: no `.exe` present). These directly price this log's
standing rule *"force Proton over native ports"* — a rule currently resting on a single data point,
Feral's Vulkan renderer in Shadow of the Tomb Raider at ~1 FPS. Neither of these is a Feral Vulkan port.

| Game | API | Notes |
|------|-----|-------|
| :star: Retrocycles | OpenGL | **Armagetron Advanced** (`org.armagetronad.*`). Native `usr/bin/Retrocycles` ELF x86-64, **not stripped, with debug_info** — which makes it the easiest thing here to debug if it misbehaves. Launched via a bash wrapper. |
| :star: Return to Dark Castle | ? | Native Unity **IL2CPP** (`GameAssembly.so` + `UnityPlayer.so`), ELF x86-64. Confirm the render API from `boot.config`/Player.log rather than assuming. |

*Batch C — engine families and API switches.*

| Game | API | Notes |
|------|-----|-------|
| :star: Heroes of Hammerwatch II | OpenGL | Custom engine + FMOD, x86-64. Reported bgfx/GL 3.2-core class — the first **modern-feature-level** GL title here; every prior GL pass is pre-GL3 fixed-function. Verify the GL version from the engine's own init line. |
| :star: Hawthorn Playtest | DX12/DX11 | Unreal, x86-64, 5.1 GB. If it ships both SM6 and SM5 shaders it is a controlled VKD3D-vs-DXVK A/B on one binary. Try `VKD3D_DISABLE_EXTENSIONS=VK_EXT_descriptor_buffer` before blaming the descriptor-buffer gap. |
| :star: Overlooting | OpenGL/Vulkan | Godot 4, x86-64. Godot silently falls back D3D12 → Vulkan → GL, so **read the startup driver line; do not infer the API.** |
| :star: Horse Magnifier | DX12? | Godot 4, x86-64. Same caveat — on-disk markers disagree, so the startup line is the result. |
| Sledding Game | DX12/DX11 | Unity IL2CPP, x86-64. The demo's DX11 pass is already logged; the retail build's added D3D12 Agility SDK is the only delta. |
| Pile Up! | DX11 | Unity, x86-64. Worth a slot **only** if the four-way `-force-d3d11/-force-d3d12/-force-vulkan/-force-glcore` harness is actually run — that prices DXVK vs VKD3D vs raw Vulkan with CPU work held constant. |
| LivingBattle | DX11 | Unity **Mono**, x86-64. The only CPU-bound Mono title installed, so the only place a JIT-under-JIT cost could show up as a frametime rather than a shrug. |
| King in the Mountain Playtest | Vulkan? | Godot 4, x86-64. Playtest licences expire — check it still launches before planning around it. |
| Big Walk | DX11/DX12 | Unity 6 IL2CPP, x86-64. **Online co-op — may need a second player**, which makes it a poor solo test. |

*Batch D — expected routine passes. Low information value; controls only.* Dicefolk (Unity IL2CPP —
the AOT baseline for LivingBattle's Mono frametimes), Mini Settlers (Unity, DX11-only), Yet Another
Zombie Defense HD (Unity; **its UNET matchmaking is dead upstream, so an online failure is not a
Spark result**), Dokimon (GameMaker), Just Move Fall Dungeon Endless Abyss (Unity), Farm RPG
(needs a live server and an account).

**DX11 — Expected to Work (DXVK sweet spot):**

| Game | API | Notes |
|------|-----|-------|
| :star: Aliens vs. Predator | DX11 | Demanding DX11 shooter (Rebellion, 2010). Good stress test. |
| :star: Borderlands GOTY Enhanced | DX11 | UE/DX11, popular co-op. Enhanced version should be smoother than original. |
| :star: Darksiders Warmastered Edition | DX11 | Remastered DX11 path. Vigil/THQ. |
| :star: Ghostrunner | DX11/DX12 | UE4 with RTX. DX11 should work, DX12 uncertain. |
| :star: Hellblade: Senua's Sacrifice | DX11 | UE4. Visually stunning. |
| :star: L.A. Noire | DX11 | Rockstar DX11. Tests whether Rockstar's FPU issues (seen in RDR2) affect DX11 titles too. |
| :star: Mafia: Definitive Edition | DX11 | Illusion Engine remake. |
| :star: Mirror's Edge | DX9/11 | Unreal Engine 3 (DICE). |
| Age of Empires III: Definitive Edition | DX11 | Bang! Engine. Same family as AoE2 DE (which works). |
| Alien Shooter 2: Reloaded | DX9 | Top-down shooter, lightweight. |
| American Truck Simulator | DX11 | SCS engine. Driving sim. |
| ASTRONEER | DX11 | UE4. |
| Back 4 Blood | DX11 | UE4. L4D spiritual successor. |
| Bulletstorm: Full Clip Edition | DX11 | UE3. |
| Anomaly Warzone Earth | DX9/11 | Tower offense, lightweight. |
| A.R.E.S. | DX9 | Side-scroller. |
| Bionic Commando Rearmed | DX9 | Capcom platformer remaster. |
| Blocks That Matter | DX9 | Indie puzzle. |
| Bunch Of Heroes | DX11 | Co-op top-down shooter. |
| Cloning Clyde | DX9 | XBLA port. |
| Command & Conquer Remastered | DX11 | Classic RTS remaster. |
| Company of Heroes / Legacy Edition | DX9/11 | Essence Engine (Relic). |
| Containment: The Zombie Puzzler | DX9 | Puzzle game. |
| Critical Mass | DX9 | Puzzle game. |
| Data Jammers: FastForward | DX9 | Indie racing. |
| Dead Horde | DX9 | Co-op zombie shooter. |
| Defense Grid: The Awakening | DX9 | Tower defense classic. |
| Delve Deeper | DX9 | Strategy. |
| Dino D-Day | DX9 | Source engine multiplayer. Should work like other Source games. |
| Dune: Spice Wars | DX11 | Shiro Games RTS. |
| EDGE | DX9 | Indie puzzle platformer. |
| Eufloria / Eufloria HD | DX9/11 | Ambient strategy. |
| Far Cry 3: Blood Dragon | DX11 | Same engine as FC3 — Ubisoft Connect blocker, but DX11 renderer works when bypassed. |
| Far Cry 4 | DX11 | Dunia Engine — Ubisoft Connect blocker expected. |
| Far Cry 5 | DX11 | Dunia Engine — Ubisoft Connect blocker expected. |
| Far Cry New Dawn | DX11 | Same engine as FC5 — Ubisoft Connect blocker expected. |
| Far Cry Primal | DX11 | Dunia Engine — Ubisoft Connect blocker expected. |
| Flight Control HD | DX9 | Casual port. |
| Foreign Legion: Buckets of Blood | DX9 | Indie shooter. |
| Fortix 2 | DX9 | Arcade puzzle. |
| Geometry Wars: Retro Evolved | DX9 | Twin-stick shooter. |
| Ghostbusters: The Video Game | DX9 | Infernal Engine. |
| GRAV | DX9/11 | UE4. |
| HOARD | DX9 | Arcade strategy. |
| Hydrophobia: Prophecy | DX11 | Third-person action. |
| inMomentum | DX9 | Parkour FPS. |
| Ironclads: Chincha Islands War 1866 | DX9 | Naval strategy. |
| Lead and Gold | DX9 | Third-person multiplayer shooter. |
| Monday Night Combat | DX11 | UE3 class-based shooter. |
| Nuclear Dawn | DX9 | Source engine FPS/RTS hybrid. Should work like other Source games. |
| Orcs Must Die! | DX9/11 | UE3 tower defense. |
| Painkiller Overdose | DX9 | Same engine as Painkiller Black. |
| Painkiller: Redemption | DX9 | Same engine as Painkiller Black. |
| Really Big Sky | DX9 | Twin-stick shooter. |
| Revenge of the Titans | DX9 | Tower defense. |
| RoboBlitz | DX9 | UE3. |
| Runespell: Overture | DX9 | RPG/card game. |
| Sanctum | DX9 | UE3 FPS/tower defense. |
| Scoregasm | DX9 | Twin-stick shooter. |
| Shattered Horizon | DX10 | DX10-only space FPS. Interesting DX10 test. |
| Sniper Elite | DX9 | Asura Engine. Same engine family as Strange Brigade (which works on Vulkan). |
| Snuggle Truck | DX9 | Physics puzzle. |
| Steel Storm: Burning Retribution | DX9 | Top-down shooter. |
| Stroke of Fate: Operation Valkyrie | DX9 | Adventure. |
| Swords and Soldiers HD | DX9 | Side-scrolling RTS. |
| Tobe's Vertical Adventure | DX9 | Platformer. |
| Trapped Dead | DX9 | Isometric zombie RTS. |
| TRAUMA | DX9 | Point-and-click puzzle. |
| Unstoppable Gorg | DX9 | Tower defense. |
| Vertex Dispenser | DX9 | Abstract strategy. |
| Your Doodles Are Bugged! | DX9 | Puzzle. |
| Zombie Shooter | DX9 | Top-down shooter. |
| Zombie Shooter 2 | DX9 | Top-down shooter. |

**DX9 — Major Titles (DXVK, high interest):**

| Game | API | Notes |
|------|-----|-------|
| :star: Batman: Arkham Asylum GOTY | DX9 | UE3, major AAA. High-profile DX9 DXVK test. |
| :star: Bully: Scholarship Edition | DX9 | Rockstar DX9. Tests Rockstar FPU behavior (RDR2 has FPU crash). |
| :star: Call of Duty 4: Modern Warfare | DX9 | IW3 engine, classic FPS. Interesting engine test. |
| :star: GTA IV: The Complete Edition | DX9 | RAGE engine. Infamously bad PC port + GFWL. Rockstar FPU test. |
| :star: GTA San Andreas | DX9 | RenderWare. Classic Rockstar. |
| :star: Mass Effect (2007) | DX9 | UE3, BioWare classic. |
| :star: Neverwinter Nights 2: Platinum | DX9 | Electron Engine (Obsidian). Complex RPG. |
| Alpha Prime | DX9 | Czech FPS (id Tech-like). |
| Battlefield 2 | DX9 | Refractor 2 engine (DICE). Old but interesting. |
| Borderlands GOTY | DX9 | UE2.5. Original version, may have quirks the Enhanced version fixed. |
| Darksiders | DX9 | Original DX9 version. |
| Dead Island | DX9 | Chrome Engine 5. |
| Depths of Peril | DX9 | Indie ARPG. |
| Deus Ex: Game of the Year Edition | DX9 | Unreal Engine 1 (1999). Classic immersive sim. |
| Deus Ex: Invisible War | DX9 | Ion Storm, modified Unreal engine. |
| DiRT | DX9 | EGO engine (Codemasters). |
| Duke Nukem Forever | DX9 | Heavily modified UE2.5. |
| GTA III | DX9 | RenderWare. |
| GTA 2 | DX9 | 2D top-down, very old. |
| GTA | DX9 | 2D top-down, original. |
| Half-Life 2: Deathmatch | DX9 | Source engine, same as HL2. |
| Hard Reset | DX9 | Flying Wild Hog. Same devs as Shadow Warrior reboot. |
| Hitman: Blood Money | DX9 | Glacier engine (IO Interactive). |
| Indigo Prophecy (Fahrenheit) | DX9 | Quantic Dream, early cinematic adventure. |
| Jade Empire: Special Edition | DX9 | BioWare, Odyssey Engine variant. |
| Just Cause | DX9 | Avalanche engine (precursor to JC3 which works). |
| Majesty 2 Collection | DX9 | Fantasy RTS. |
| Manhunt | DX9 | RenderWare (Rockstar). Another Rockstar FPU test. |
| Max Payne 2 | DX9 | MAX-FX engine (Remedy). |
| Medal of Honor: Airborne | DX9 | UE3. |
| Medal of Honor (2010) SP + MP | DX9 | UE3 (SP) / Frostbite 1 (MP). Interesting dual-engine. |
| Midnight Club II | DX9 | RAGE predecessor (Rockstar). |
| Mount & Blade | DX9 | Custom engine. |
| Panzer Dragoon: Remake | DX9/11 | UE4 remake. |
| PAYDAY: The Heist | DX9 | Diesel engine. |
| Psychonauts | DX9 | Double Fine, custom engine. |
| Red Orchestra: Ostfront 41-45 | DX9 | UE2.5. |
| Saints Row 2 | DX9 | Notoriously bad PC port. Interesting stress test. |
| Sonic Adventure DX | DX9 | Dreamcast port. |
| Star Wars: Battlefront 2 Classic | DX9 | Pandemic, classic. |
| Star Wars: Empire at War Gold | DX9 | Petroglyph RTS. |
| Street Fighter IV | DX9 | MT Framework (Capcom). |
| The Elder Scrolls IV: Oblivion GOTY (2009) | DX9 | Gamebryo engine. Not the UE5 remaster. |
| The Witcher | DX9 | Aurora Engine (BioWare/CD Projekt, 2007). |
| The Witcher 2 | DX9 | RED Engine. |
| Titan Quest / Anniversary / Immortal Throne | DX9 | Iron Lore ARPG. Three versions installed. |
| ToCA Race Driver 3 | DX9 | Codemasters. |
| Torchlight | DX9 | OGRE engine. Diablo-like ARPG. |
| Trine | DX9 | Frozenbyte custom engine. |
| Unreal Gold | DX9 | Unreal Engine 1 (1998). |
| Unreal II: The Awakening | DX9 | Unreal Engine 2. |
| Unreal Tournament GOTY | DX9 | Unreal Engine 1. |

**id Tech Engine Family — Diagnostic Priority:**

These test the id Tech 4 FPU crash pattern (DOOM 3, BFG, Prey all crash on x87 FPU validation) and whether id Tech 5 inherits the issue. **Note (2026-09-07):** id Tech **2** is now confirmed fine — Daikatana runs excellently at 32-bit x86 over OpenGL — so the fault is specific to id Tech 4's per-frame assertion rather than x87 translation generally. id Tech 3 (Q3A) and id Tech 6+ (DOOM 2016, Eternal) work fine.

| Game | Engine | Notes |
|------|--------|-------|
| Quake 4 | id Tech 4 | **TESTED 2026-09-07 — moved to Known Issues.** Dies on frame 1. The staged `autoexec.cfg` diagnostic worked exactly as intended: the engine printed its whole x87 environment one line before the FatalError. |
| :star: RAGE | id Tech 5 (OpenGL) | **Critical test.** Bridges broken id Tech 4 and working id Tech 6. Does id Tech 5 still have x87 FPU checks? |
| :star: The Chronicles of Riddick: Assault on Dark Athena | Modified id Tech 4 (Starbreeze) | Third-party id Tech 4 variant. Tests if the FPU issue is in shared engine code or id-specific. |
| :star: DEATHLOOP | Void Engine (id Tech variant) | Arkane's id Tech fork. Tests whether Arkane's branch has FPU issues. Vulkan renderer. |
| Return to Castle Wolfenstein | id Tech 3 (OpenGL) | Q3A (same engine) works. Should confirm id Tech 3 is solid. |
| Daikatana | id Tech 2 (Quake II engine) | Ion Storm. |
| HeXen II | id Tech 2 (Quake engine) | Raven Software. |
| Hexen: Deathkings of the Dark Citadel | id Tech 1 | Hexen expansion. |
| Quake | id Tech 1/2 | Original Quake, very lightweight. |
| Quake II expansion packs (Ground Zero, The Reckoning) | KEX (remaster) | Same engine as working Quake 2 remaster. Should work. |
| Quake III: Team Arena | id Tech 3 | Expansion for working Q3A. |
| Quake Mission Packs (Scourge of Armagon, Dissolution of Eternity) | id Tech 1 | Original Quake expansions. |
| DOOM 3: Resurrection of Evil | id Tech 4 | Expansion — same engine as broken DOOM 3. Expect same FPU crash. |

**Source Engine — Expected to Work (HL2, CS:S, etc. all confirmed):**

| Game | Notes |
|------|-------|
| Counter-Strike | GoldSrc (HL1 engine). |
| Counter-Strike: Condition Zero | GoldSrc. |
| Darkest Hour: Europe '44-'45 | Red Orchestra mod (UE2.5). |
| Day of Defeat: Source | Source engine. |
| Deathmatch Classic | GoldSrc. |
| Garry's Mod | Source engine. Community-reported working. |
| Half-Life: Blue Shift | GoldSrc. |
| Half-Life: Opposing Force | GoldSrc. |
| Half-Life: Source | Source engine remake of HL1. |
| Portal | Source engine. Should work like HL2/Portal 2. |
| Portal 2 | Source engine. Should work. |
| Team Fortress Classic | GoldSrc. |
| Zeno Clash | Source engine. |

**OpenGL / HPL Engine — Uncertain (FEX GL thunks enabled):**

| Game | API | Notes |
|------|-----|-------|
| :star: Amnesia: The Dark Descent | OpenGL (HPL2) | Frictional Games. Tests HPL2 engine under FEX GL thunks. |
| :star: Star Wars: Knights of the Old Republic | OpenGL | BioWare Odyssey Engine. Classic RPG. |
| Aliens versus Predator Classic 2000 | OpenGL | Very old (1999). |
| Penumbra: Overture / Black Plague / Requiem | OpenGL (HPL1) | Frictional Games, predecessor to Amnesia. |
| Serious Sam Classics: Revolution | OpenGL | Serious Engine 1. |
| Serious Sam Classic: The First Encounter | OpenGL | Serious Engine 1. |
| Serious Sam Classic: The Second Encounter | OpenGL | Serious Engine 1. |

**DX11 Remasters / Newer (DXVK):**

| Game | API | Notes |
|------|-----|-------|
| Serious Sam Fusion 2017 | DX11/Vulkan | Serious Engine 4. May use Vulkan natively. |
| Serious Sam HD: The First Encounter | DX9/11 | Serious Engine 3. |
| Serious Sam HD: The Second Encounter | DX9/11 | Serious Engine 3. |
| Serious Sam: The Random Encounter | DX9 | RPG spinoff. |
| Serious Sam Double D XXL | DX9 | Side-scroller spinoff. |

**DX12 — May Work (VKD3D-Proton, mixed results):**

| Game | API | Notes |
|------|-----|-------|
| Elden Ring: Nightreign | DX12 | Same engine as Elden Ring — base game crashes (descriptor_buffer). Expect same result. |
| Far Cry 6 | DX12 | Dunia Engine, DX12 primary renderer — Ubisoft Connect blocker expected. |
| Grand Theft Auto V Enhanced | DX12 | New RAGE engine build, DX12-only. Rockstar Launcher may be an obstacle (same issue as RDR2). |

**Classic / DOS / ScummVM / Point-and-Click:**

| Game | Notes |
|------|-------|
| Commander Keen Complete Pack | DOS. |
| Delta Force 1 / 2 / Land Warrior / Task Force Dagger | Voxel engine (NovaLogic). |
| Harvester | DOS FMV adventure (1996). |
| Indiana Jones and the Fate of Atlantis | ScummVM/DOS. LucasArts classic. |
| Indiana Jones and the Last Crusade | ScummVM/DOS. LucasArts classic. |
| Loom | ScummVM/DOS. LucasArts classic. |
| The Dig | ScummVM/DOS. LucasArts classic. |
| The Secret of Monkey Island: Special Edition | DX9 remaster with classic mode. |
| Star Wars: Dark Forces | DOS (Build engine variant). |
| Star Wars: Jedi Knight: Dark Forces II | DX (DirectDraw/D3D, 1997). |
| Star Wars: Jedi Knight: Mysteries of the Sith | DX (same engine as JK:DF2). |
| Star Wars: Starfighter | DX9. |
| Wolfenstein 3D: Spear of Destiny | DOS. |
| X-COM: UFO Defense / Terror from the Deep / Interceptor / Apocalypse / Enforcer | DOS-era strategy classics. |

**Indie / Lightweight / 2D (likely to work, low priority):**

| Game | Notes |
|------|-------|
| And Yet It Moves | Physics platformer. |
| Armikrog | Point-and-click (Pencil Test Studios). |
| Aquaria | 2D metroidvania. |
| Atom Zombie Smasher | Strategy. |
| Beat Hazard | Twin-stick music shooter. |
| Before the Echo | Rhythm RPG. |
| Ben There, Dan That! / Time Gentlemen, Please! | Point-and-click comedy. |
| Binding of Isaac | Flash-based roguelike. |
| BIT.TRIP RUNNER | Rhythm platformer. |
| Blackwell Legacy / Unbound / Convergence | AGS adventure games. |
| Botanicula | Amanita Design, point-and-click. |
| Braid | DX9 puzzle platformer. |
| Breath of Death VII / Cthulhu Saves the World | Retro RPGs. |
| Cave Story+ | Classic indie platformer. |
| Chains | Physics puzzle. |
| Cogs | 3D puzzle. |
| Crayon Physics Deluxe | Physics sandbox. |
| Cricket Revolution | Sports. |
| Crysis Wars | DX10. Multiplayer standalone for Crysis Warhead. |
| Darwinia / Multiwinia / Uplink / DEFCON | Introversion Software bundle. |
| Dinner Date | Experimental narrative. |
| Disciples II: Gallean's Return | Turn-based strategy. |
| Dungeons of Dredmor | Roguelike. |
| Dwarf Fortress | SDL/OpenGL. Very lightweight graphically. |
| Eets | Puzzle. |
| Fate of the World | Strategy. |
| FOTONICA | First-person runner. |
| Fractal: Make Blooms Not War | Puzzle. |
| Freedom Force / vs. the 3rd Reich | Irrational Games, superhero RTS. |
| Frozen Synapse | Turn-based tactics. |
| Gemini Rue | AGS adventure. |
| Gish | Physics platformer. |
| Gratuitous Space Battles | Strategy. |
| Greed Corp | Turn-based strategy. |
| Hack, Slash, Loot | Roguelike. |
| Hacker Evolution / Untold / Duality | Hacking sim. |
| Hammerfight | Physics combat. |
| Inside a Star-filled Sky | Recursive shooter. |
| ISLANDERS | Minimalist city builder. |
| Jamestown | Shoot-em-up. |
| Jolly Rover | Point-and-click. |
| LIMBO | Atmospheric platformer. |
| Lugaru HD | 3D combat. |
| Lume | Puzzle adventure. |
| Machinarium | Amanita Design, point-and-click. |
| Making History: The Calm & The Storm | Grand strategy. |
| Marathon | Bungie (upcoming reboot). |
| NightSky | Physics platformer. |
| Nimbus | Flying puzzle. |
| Numen: Contest of Heroes | ARPG. |
| Oddworld: Abe's Oddysee / Abe's Exoddus | Classic platformers. |
| Oddworld: Munch's Oddysee / Stranger's Wrath HD | 3D Oddworld. |
| On the Rain-Slick Precipice of Darkness Ep1/Ep2 | Penny Arcade RPG. |
| PixelJunk Eden | Platformer. |
| Plants vs. Zombies: GOTY | PopCap classic. |
| Poker Night at the Inventory | Telltale card game. |
| The Polynomial | Fractal music game. |
| QuantZ | Puzzle. |
| Raycatcher | Puzzle. |
| Return to Dark Castle | Platformer. |
| RTX Sweeper | RTX demo. |
| Saira | Platformer. |
| Samorost 2 | Amanita Design. |
| Shadowgrounds / Shadowgrounds: Survivor | Top-down shooters (Frozenbyte). |
| Shank | Side-scrolling brawler. |
| SpaceChem | Puzzle. |
| Star Raiders | Atari classic remake. |
| Super Meat Boy | Hardcore platformer. |
| Terraria | 2D sandbox. Very popular. |
| The Alien Way | Indie. |
| The Dream Machine | Clay-animated adventure. |
| The Suicide of Rachel Foster | UE4. |
| Toki Tori | Puzzle platformer. |
| VVVVVV | Platformer. |
| Windosill | Art toy. |
| Worms Armageddon | 2D classic. |
| World of Goo | Physics puzzle. |
| Zen Bound 2 | 3D puzzle. |

**Classic Doom — TODO: Iterate launch options:**

| Game | Notes |
|------|-------|
| DOOM + DOOM II / DOOM II / Final Doom | Multiple launch options (DOS, non-DOS, remastered) with varying results. Need to test each configuration. |

### Downloading / Not Yet Installed

| Game | State | Notes |
|------|-------|-------|
| Dota 2 | Needs download | Source 2 engine. Native Linux build may have same issues as CS2 (requires Proton). |

### Known Not to Launch

- Lara Croft: Angel of Darkness
- Lara Croft and the Guardian of Light

## Other Game Clients on ARM64

The Cortex-X925/A725 cores in the DGX Spark do not support 32-bit ARM instructions, so Box86 is not an option. All x86 translation must go through FEX-Emu or Box64 (with BOX32 mode for 32-bit x86).

### Confirmed Working on ARM64

| Client | Translation Layer | Notes |
|--------|-------------------|-------|
| **Steam** | FEX-Emu | Best supported path. NVIDIA autoinstaller + Canonical ARM64 Snap both work. |
| **Heroic Games Launcher** (Epic/GOG/Amazon) | Box64 + Wine/Proton | Confirmed on ARM64 SBCs. No official ARM64 binary — must compile from source. Box64 v0.2.2+ required for Electron/libcef. |
| **CrossOver ARM64 Preview** | Native ARM64 Wine | Commercial. Mentioned working on DGX OS in Level1Techs thread. No emulation layer needed for the launcher itself. |
| **Battle.net** | Box64 v0.4.0+ Wine | Partially working — "getting stable," some games launch. |

### Likely to Work (manual setup required)

| Client | Notes |
|--------|-------|
| **Lutris** | Python/GTK app, ARM64 packages exist. Tries to download x86 runners by default — needs manual config to use Box64/FEX Wine runners. |
| **Minigalaxy** (lightweight GOG client) | Pure Python/GTK, should run natively on ARM64. Games still need Box64/FEX. |
| **GOG direct installers** | Shell script installers work via `box64 script.sh`. Linux-native GOG games through Box64, Windows titles through Box64 + Wine. |

### Known Not to Work

| Client | Why |
|--------|-----|
| **Bottles** | Flatpak is x86_64 only, bundled Wine runners have no ARM64 builds. |
| **EA App** | Windows-only, poor Wine compatibility even on x86 Linux. |
| **Ubisoft Connect** | Same — no confirmed ARM64 reports. |
| **Epic Games Store** (native client) | Barely works on x86 Wine. Use Heroic instead. |
| **GOG Galaxy** | No Linux client exists (any architecture). |
| **itch.io app** | No ARM64 build. Unconfirmed via emulation. |

## Native ARM64 Games (No Translation Overhead)

These games run natively on ARM64 — no FEX-Emu, Box64, Proton, or DXVK in the loop. The entire stack is native: ARM64 binary → native OpenGL/Vulkan → native NVIDIA driver → GPU. This eliminates the x86 translation bottleneck entirely and avoids all Vulkan thunk gaps.

| Game | Install | Why It's Interesting on Spark |
|------|---------|-------------------------------|
| **Minecraft Java Edition** | `flatpak install flathub org.prismlauncher.PrismLauncher` | Java runs natively on ARM64. PrismLauncher handles LWJGL ARM64 library swapping automatically. With 128 GB RAM and the GB10, this may be the best Minecraft machine ever built — massive render distances, heavy shader packs (Iris/Sodium) at native speed. |
| **SuperTuxKart** | `sudo apt install supertuxkart` or Flatpak | Native Vulkan renderer, ARM64 builds available. Good native performance benchmark. |
| **0 A.D.** | `sudo apt install 0ad` | Open-source RTS (Age of Empires-like). CPU-heavy with large battles — 10x Cortex-X925 cores shine without translation overhead. |
| **OpenMW** (Morrowind engine) | Build from source or Flatpak | Open-source Morrowind reimplementation. Native ARM64, OpenGL. Load the entire game with texture mods into 128 GB RAM. |
| **Veloren** | Build from source (Rust) | Voxel RPG, Vulkan via wgpu. Good test of native Vulkan performance vs translated games. |
| **Xonotic** | Flatpak (aarch64) | Arena FPS, Darkplaces engine, OpenGL. Good for raw frame rate testing without translation. |

## Display Notes

> ### ⚠️ HDMI 2.1 FRL link training fails at 5120×1440 — use DisplayPort (2026-09-06)
>
> Switched the G9 from USB-C DisplayPort to **HDMI** on one boot. Result: **no display at all**, and
> the driver silently retrying forever:
>
> ```
> nvidia-modeset: WARNING: GPU:0: HDMI FRL link training failed.     (x10)
> ```
>
> Symptoms that make this look like a dead GPU when it is not: every DRM connector reads
> `disconnected`, **no EDID on any connector**, `nvidia-smi -q` says `Display Active: Disabled`,
> and forcing a re-probe (`echo detect > /sys/class/drm/card*-HDMI-A-1/status`) changes nothing.
> **Crucially there is no `Xid`** — the GPU is healthy; only the display link failed.
>
> **Cause.** 5120×1440 needs more bandwidth than HDMI 2.0 TMDS carries, so the driver must negotiate
> HDMI 2.1 **FRL** (Fixed Rate Link). NVIDIA's Linux driver has **no DSC**
> (see below), so the mode must go out uncompressed — right at the top of what FRL can do, with no
> headroom for a marginal cable. FRL training fails, the link never comes up, and no EDID handshake
> ever completes.
>
> **Fix: use USB-C DisplayPort.** It drives 5120×1440 @ 120 Hz on this rig without complaint.
> Switching the cable back restored the display **with no reboot**. If you need HDMI specifically it
> requires an **Ultra High Speed (48 Gbps) certified** cable — one that works fine at 4K60 will still
> fail here.
>
> **Diagnostic order for "no signal" on this box:** check for an `Xid` first (GPU fault vs link
> fault), then `cat /sys/class/drm/card*/edid | wc -c` (zero = no handshake), then
> `dmesg | grep -i 'link training'`. Do not assume a runaway process is holding the display — that
> was the wrong first guess here and it cost time.

Measured on the ZGX Nano + Samsung Odyssey G9 OLED, 2026-09-05 (`xrandr`, X11 `:1`):

- **The active output is `USB-C-2` — DisplayPort 1.4a over USB-C alt mode, not HDMI.** Earlier
  revisions of this document said HDMI 2.1a; that was wrong for this rig. The DGX Spark testing was
  on HDMI.
- **5120×1440 offers only 120.00 Hz and 60.00 Hz.** Currently running `5120x1440 @ 120.00*`.
- **The 120 Hz ceiling is a DSC limitation, not a connector one.** 5120×1440 @ 240 Hz needs Display
  Stream Compression; NVIDIA's Linux driver does not implement it. Switching HDMI 2.1a → DP 1.4a
  therefore changes nothing at full resolution — a useful negative result, since the obvious guess is
  that DP would help.
- **240 Hz *is* available below full resolution**, if you would rather have refresh than pixels:

  | Mode | Max rate |
  |------|----------|
  | 5120×1440 (native) | **120.00 Hz** |
  | 3840×1080 (ultrawide, reduced) | **239.96 Hz** |
  | 2560×1440 | 239.98 Hz |
  | 1920×1080 | 239.99 Hz |

  Note `3840x1080` is the mode NVIDIA's own Cyberpunk-on-Spark guide targets, and the
  [Cyberpunk row](#tested-by-agb) in this log was recorded at that resolution.
- **DLSS upscaling helps**: render at a lower internal resolution, output at native — the right lever
  on a 273 GB/s part. See [Why DLSS 4 Matters](#why-dlss-4-matters).

## Key Resources

- [FEX Autoinstaller (NVIDIA)](https://github.com/esullivan-nvidia/fex_autoinstall)
- [Vulkan Fix Gist](https://gist.github.com/solatticus/14313d9629c4896abfdf57aaf421a07a)
- [Box64](https://github.com/ptitSeb/box64) — currently v0.4.4
- [Canonical ARM64 Steam Snap](https://discourse.ubuntu.com/t/call-for-testing-steam-snap-for-arm64/74719)
- [Level1Techs GB10 Gaming How-To](https://forum.level1techs.com/t/nvidia-spark-gb10-msi-edgexpert-running-steam-games-cyberpunk-2077-doom-eternal-and-more-quickie-how-to/240557)
- [NVIDIA Developer Forum: Vulkan on GB10](https://forums.developer.nvidia.com/t/vulkan-on-nvidia-dgx-spark-gb10-working-repeatable/356570)
- [DGX Spark Software Updates 02/2026](https://forums.developer.nvidia.com/t/dgx-spark-software-updates-02-2026/360362)
- [NVIDIA Unix driver versions](https://www.nvidia.com/en-us/drivers/unix/) — the page to watch for a DLSS 5-capable Linux driver
- [Proton #9439 — re-enable dxvk-nvapi on aarch64](https://github.com/ValveSoftware/Proton/issues/9439) — why Proton 11.0 (ARM64) has no DLSS
- [NVIDIA Developer Forum: DLSS support for GB10/Spark?](https://forums.developer.nvidia.com/t/dlss-support-for-gb10-spark/364161)
- [GeForce driver 616.64 — DLSS 5 launch notes](https://www.nvidia.com/en-us/geforce/news/nba-2k27-dlss-5-3d-guided-neural-rendering-geforce-game-ready-driver/) — the 616.64 / Streamline 2.14 requirement
- [Valve Proton releases](https://github.com/ValveSoftware/Proton/releases)
