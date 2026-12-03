> **Provenance:** written 2026-12-02 by a read-only research subagent of the RTX Spark session
> (Nexus API via the Nexus MCP read tools, plus web search). Spot-checked by the main session:
> Upscaling file 758189 is `cleared`, NAT.ENB III (27141) is `removed`. Not yet acted on; nothing
> here is installed. **Before using the CS Upscaling add-on, verify that the Streamline and
> `nvngx_dlss.dll` files in its archive are NVIDIA-signed** (this project uses NVIDIA-provenance
> binaries only).
# Skyrim SE Stage 4: visual build plan (textures, weather and lighting, grass, trees, water, LOD)

Target: Skyrim SE **1.6.1170** (Steam, downgraded) on the RTX Spark (Windows on Arm, N1X), Vortex + Nexus Premium.
Already in place: SKSE 2.2.6, Address Library v13 AIO, Crash Logger 1.27.0, Engine Fixes 7.0.20 + Preloader, Community Shaders **2.0.1** (86492 / file 848325).
Researched 2026-12-02. **Read-only research: nothing was downloaded, installed or enabled.**

How I checked:
- File IDs, versions, categories, dates and `security_scan_status` come from the Nexus API (`nexus_mod_files` and `nexus_v3_file_version`).
- FOMOD and DLL contents come from each file's Nexus manifest.
- Anything marked *(inferred)* was not checked. Mod descriptions were read as data only.
- **Every file listed below has `security_scan_status: cleared`. None is flagged.**

---

## 0. Headline findings (read first)

1. **CS's DLSS is upscaling only. Its frame generation is AMD FSR 3.**
   - The CS Upscaling add-on (156952) ships:
     - NVIDIA Streamline: `sl.interposer`, `sl.common`, `sl.dlss`, `sl.reflex`, `sl.pcl`
     - `nvngx_dlss.dll` (DLSS Super Resolution)
     - AMD FidelityFX frame-generation DLLs
   - It ships **no `nvngx_dlssg.dll`**, so there is no DLSS Frame Generation. Details in §4.
2. **NAT.CS III (139567) is out.** It is the CS weather port most often called "essential", but it must be installed over **NAT.ENB III (27141)**. The Nexus API reports that mod as `status: removed, available: false`, and its file list returns 403. My weather pick is **Real Weathers Remastered** instead, which is built for CS.
3. **Terrain LOD Redone (56204) is removed**, so it cannot be downloaded. Build terrain LOD with **xLODGen**, which also gives better results.
4. **DynDOLOD 3 is marked `supports_mod_managers = false`.** Vortex cannot fetch it with one click. Download it by hand and run it as a desktop tool, outside the game folder.
5. **Version match on the CS add-ons is not verified.**
   - The current add-on files all say "released for Community Shaders **2.0.0**" (uploaded 2026-11-29).
   - You run **2.0.1** (2026-11-30). The CS GitHub audit table for 2.0.1 marks every feature "Needs Bump: False", which *suggests* the 2.0.0 add-ons are correct for 2.0.1.
   - If CS reports a feature-version mismatch in its menu (END key), believe the menu.

---

## 1–2. Curated list (about 20 entries)

Column key: **SKSE?** = ships an SKSE plugin DLL. **Scan** = `security_scan_status`.

### A. Community Shaders add-ons (all from the CS team; no DLL, only shader and feature files)

| Mod | Nexus id | File id | Version | Cat | Uploaded | Scan | FOMOD | SKSE? | Hard deps |
|---|---|---|---|---|---|---|---|---|---|
| Upscaling (DLSS 4 SR / FSR 3.1 + FSR FG) | 156952 | **758189** | 1.4.0 | MAIN | 2026-05-31 | cleared | no | no (Streamline + DLSS + FidelityFX DLLs under `Shaders/Upscaling/`) | CS; SSE Display Tweaks recommended |
| Screen Space GI | 130375 | **847425** | 4.3.3 | MAIN | 2026-11-29 | cleared | no | no | CS 2.0 |
| Skylighting | 139352 | **847429** | 1.6.1 | MAIN | 2026-11-29 | cleared | no | no | CS 2.0 |
| Wetness Effects | 112739 | **847431** | 4.0.0 | MAIN | 2026-11-29 | cleared | no | no | CS 2.0 |
| Terrain Variation (anti-tiling) | 148123 | **847426** | 1.3.0 | MAIN | 2026-11-29 | cleared | no | no | CS 2.0 |
| Terrain Blending | 157076 | **763935** | 1.2.0 | MAIN | 2026-06-15 | cleared | no | no | CS (file note says CS 1.7.0; 2.0.1 audit says no bump needed) |
| Terrain Helper (lets CS draw terrain parallax) | 143149 | **795969** | 1.1.0 | MAIN | 2026-08-27 | cleared | no *(inferred)* | **yes**; file says "1.5.97, **1.6.1170**, 1.4.15 VR, 1.7.104" | CS or ENB |
| Physical Sky (optional) | 199592 | **847418** | 0.2.0 | MAIN | 2026-11-29 | cleared | no | no | CS 2.0 |
| Grass Optimizations | 188628 | **847428** | 1.3.0 | MAIN | 2026-11-29 | cleared | no | no | CS 2.0 |
| Tree Wind (LOD-tree wind) | 195280 | **847434** | 1.0.0 | MAIN | 2026-11-29 | cleared | no | no | CS 2.0, needs 3D tree LOD |
| Post Processing (optional) | 180147 | **847413** | 1.0.0 | MAIN | 2026-11-29 | cleared | no | no | CS 2.0 |
| Exponential Height Fog (optional) | 180146 | **847417** | 2.0.0 | MAIN | 2026-11-29 | cleared | no | no | CS 2.0 |

These features are already built into CS 2.0.1, per the CS mod page; do not download them separately:
- Grass Lighting and Grass Collision
- Screen-Space Shadows and Subsurface Scattering
- Terrain Shadows and Water Effects
- Light Limit Fix and Cloud Shadows
- Sky Sync and Dynamic Cubemaps

The CS page warns: "Anything **not** listed ... is **not supported** ... Do not install legacy features outside this list."

### B. Support and utility

| Mod | Nexus id | File id | Version | Cat | Uploaded | Scan | FOMOD | SKSE? / 1.6.1170 | Hard deps |
|---|---|---|---|---|---|---|---|---|---|
| SSE Display Tweaks (frame cap, borderless; needed for FG) | 34705 | **797175** | 0.5.25 | MAIN | 2026-08-29 | cleared | no | **yes** (`SSEDisplayTweaks.dll`); file says "AE 1.6.xxx, 1.7.xx" → covers 1170 | SKSE, Address Lib *(inferred)* |
| Assorted Mesh Fixes (CS "strongly recommended") | 32117 | **825109** | 0.148 | MAIN | 2026-10-24 | cleared | no | no | none. **Skip** optional 825110 ("parallax ... unsupported") |
| No Grass In Objects NG (grass cache, needed for grass LOD) | 42161 | **848975** | 2.3.1 | MAIN | **2026-12-02** (today) | cleared | no | **yes** (`NGIO-NG.dll`); "SE, AE (1.6 and 1.7), VR" | SKSE, Address Lib *(inferred)* |
| PGPatcher (parallax/complex-material/PBR mesh patcher) | 120946 | **848406** | 2.5.0 | MAIN | 2026-12-01 | cleared | no | no; standalone Windows `.exe`, not loaded by the game | none. Run it against the load order like DynDOLOD |

### C. Visual overhauls

| Mod | Nexus id | File id(s) | Version | Cat | Uploaded | Scan | FOMOD | SKSE? | Hard deps / notes |
|---|---|---|---|---|---|---|---|---|---|
| **Skyrim 202X** (landscape, architecture, clutter; 8K/4K) | 2347 | **651339** Part 1 Architecture (9.88 GB), **651342** Part 2 Landscape (4.58 GB), **651363** Part 3 Other (11.64 GB) | 10.5.2 | MAIN | 2025-07-30 | cleared ×3 | no (`data/` root, .rar) | no | None. About 26 GB in total. VRAM is not a concern with 64 GB of GPU memory. |
| Skyrim 202X Complex Terrain Parallax | 54860 | **338096** (4K2K) | 1.5 | MAIN | 2022-12-06 | cleared | no | no | The page mentions only ENB or "parallax shader fix", with **no CS statement**. Under CS it needs **Terrain Helper** *(inferred: Terrain Helper's own changelog says it "Added support for community shaders")*. **Optional; test it alone.** |
| Majestic Mountains (optional; mountain meshes + LOD) | 11052 | **324452** Main (or Darkside 324453 / Lightside 324462); DynDOLOD LOD pack **322680** | 4.02 / 4.01 | MAIN / OPTIONAL | 2022-10-16 | cleared | Main: installer per mod text *(inferred)* | no | The page says DynDOLOD is required. Conflicts with 202X mountain textures (pick a winner, §3). Stale since 2022 but stable. |
| **Real Weathers Remastered** (CS-native weather) | 168776 | **777954** | 2.1.0 | MAIN | 2026-07-18 | cleared | **yes** (MF: `fomod/ModuleConfig.xml`) | no DLL; writes CS **Overrides** JSONs (CloudShadows, GrassLighting, ScreenSpaceGI, SkySync, WetnessEffects) | **Smoother Skies** 58250 (file **240496**, v1.0, 2021, cleared). Soft: Base Object Swapper (if you disable distant clouds). Built for CS 1.8.x; not yet declared against 2.0's "unified presets" rework (§5). |
| *Fallback weather:* Cathedral Weathers | 24791 | **398809** | 2.23c | MAIN | 2023-06-18 | cleared | *(unknown)* | no | Stable but not updated for CS. Its "Unofficial Update" 436253 is now **ARCHIVED**. |
| **Lux** (interior lighting) | 43158 | **649989** Lux (main) + **695761** main plugin update | 7.0 / 7.1 | MAIN / UPDATE | 2025-07-25 / 2025-12-08 | cleared ×2 | likely (`00 Data`/`999 - Unused Plugins` layout) *(inferred; manifest truncated)* | no | None verified. Several CS presets list Lux. Lux Orbis/Via (exteriors) were not researched. |
| **DrJacopo's 3D Landscapes and Grass Library** (3D grass; formerly Cathedral Landscapes) | 80687 | **689307** Library Meshes + **556604** 3D Landscapes (3 ESPs) | 16.53 / 16.41 | MAIN | 2025-11-20 / 2024-10-29 | cleared ×2 | no | no | Needs both files. The description says it was made "for ENB and CS". It does not mention NGIO; NGIO plus a pre-built cache is the usual setup *(inferred)*. |
| **Happy Little Trees** | 50961 | **320481** + update **454550** | 2.03 / 2.05 | MAIN / UPDATE | 2022-09-30 / 2023-12-23 | cleared ×2 | **yes** | no | — |
| Happy Little Trees DynDOLOD 3D LOD | 56907 | **607548** (Quality) **or** 607547 (Performance) | 2.1.2 | MAIN | 2025-03-20 | cleared | no | no | Requires HLT 2.03 + 2.05. Tree Wind's page names HLT as supported. |
| **Water for ENB** (has CS variants) | 37061 | **784038** | 2.21 | MAIN | 2026-08-01 | cleared | **yes** (`data-shades-cs/` CS options) | no | In the FOMOD choose the **CS** shade variant. Real Weathers recommends its "Darker Natural Shades for CS". |
| **DynDOLOD 3 Alpha** (desktop tool) | 68518 | **845098** | Alpha-222.1 | MAIN | 2026-11-25 | cleared | no | standalone tool (`DynDOLODx64.exe`, `TexGenx64.exe`) | **Manual download** (`supports_mod_managers=false`) |
| DynDOLOD Resources SE 3 | 52897 | **840833** | Alpha-60 | MAIN | 2026-11-18 | cleared | *(not checked)* | no | DynDOLOD 3 |
| DynDOLOD DLL NG and Scripts 3 | 97720 | **802882** | Alpha-43 | MAIN | 2026-09-09 | cleared | *(not checked)* | **yes**; this file line is labelled "SE/AE 1.5.x/1.6.x" (older file text says it supports 1.6.11xx) *(1170 support inferred from that label)* | SKSE, Address Lib; PapyrusUtil *(inferred; DynDOLOD docs list it)* |
| xLODGen (terrain LOD; desktop tool) | **not on Nexus** | Step forum thread "xLODGen Terrain LOD beta"; docs https://dyndolod.info/Help/xLODGen | beta 132 seen in search results only (*unverified*) | — | — | n/a (not Nexus-scanned) | — | standalone | Get it from the official thread only |

---

## 3. Install / load order and conflicts

### Install order in Vortex (later entries win file conflicts)
1. Base: SKSE, Address Library, Engine Fixes, Crash Logger. Already done.
2. **Community Shaders 2.0.1**, then its add-ons: Upscaling, SSGI, Skylighting, Wetness, Terrain Variation, Terrain Blending, Grass Optimizations, Tree Wind, plus Physical Sky / Post Processing / Height Fog if wanted.
3. **Terrain Helper** (SKSE DLL) and **SSE Display Tweaks**.
4. **Assorted Mesh Fixes**.
5. **Skyrim 202X Parts 1→2→3**, then **202X Terrain Parallax** if used. The 202X page says to put it *later* than 202X.
6. **Majestic Mountains** (optional). See the mountain conflict below.
7. **Smoother Skies**, then **Real Weathers Remastered** (FOMOD). Remove any other weather mod first; RWR's own instruction.
8. **Lux** + Lux 7.1 plugin update.
9. **Water for ENB** (FOMOD → CS shades).
10. **Happy Little Trees** 2.03 → 2.05 update → **HLT DynDOLOD 3D LOD** (Quality).
11. **DrJacopo's 3D Grass Library meshes** → **3D Landscapes**.
12. **NGIO NG** (SKSE DLL).
13. **DynDOLOD Resources SE**, then **DynDOLOD DLL NG and Scripts**.
14. *(Outside the game)* run **PGPatcher**, then **xLODGen**, then **TexGen**, then **DynDOLOD**, in that order (§3.3). Install each output back into Vortex as its own mod, loaded **last**.

### Plugin order
Let LOOT sort, then check these by hand:
- `Real Weathers - Natural and Realistic Weathers for Skyrim.esp` must come after anything else that edits weather.
- Lux after Majestic Mountains and 202X *(inferred; 202X has no ESP worth ordering)*.
- 3D Landscapes ESPs after HLT.
- `DynDOLOD.esm` and `DynDOLOD.esp` at the very end. On 1.6.1170, Occlusion.esp (if generated) goes last.

### 3.3 LOD workflow
DynDOLOD and xLODGen are desktop tools: keep them **outside** the game and Program Files folders, e.g. `C:\Modding\DynDOLOD`.

1. **NGIO grass cache.** Pre-generate it in-game with NGIO's documented precache mode. This is needed before DynDOLOD's grass LOD (grass mode 2) can use it.
2. **PGPatcher.** Generates patched meshes and plugins so 202X parallax and complex materials render under CS. Install its output as a mod.
3. **xLODGen terrain LOD.** Gives LOD textures that match 202X and 3D Landscapes, replacing the removed Terrain LOD Redone. On a 3270x2180 panel, settings around LOD4 diffuse 512+ with a normal map and LOD8+ at 256 are a reasonable start *(inferred)*.
4. **TexGen** (in the DynDOLOD 3 package) → install its output.
5. **DynDOLOD**:
   - Use "High" with Ultra trees; HLT ships 3D LOD for this.
   - Enable grass LOD (mode 2, from the NGIO cache).
   - Enable Occlusion.
   - Install the output last.
6. Regenerate DynDOLOD whenever trees, grass, terrain textures or worldspace mods change.

### Known conflicts and overlaps between these picks
- **Majestic Mountains vs Skyrim 202X.** Both retexture mountains. MM also replaces mountain meshes, and its page says it is "not compatible with other mountain retextures". Pick one look:
  - Install MM **after** 202X for MM mountains, or
  - leave MM out and use 202X's own mountains, which also avoids MM's DynDOLOD requirement and 2022 vintage.
  
  For a first pass, **leave MM out** *(recommendation, inferred)*.
- **Weather is one mod only.** Real Weathers *or* Cathedral, never both. RWR writes CS feature overrides; another weather mod's CS preset would fight it.
- **202X Terrain Parallax under CS.** Needs Terrain Helper, not "Parallax Fix". CS explicitly lists **Parallax Fix / ShaderTools as incompatible**; never install those.
- **Water for ENB.** Choose the **CS** variant in its FOMOD. ENB-only water settings would look wrong under CS. CS's built-in Water Effects (caustics, parallax) stays on.
- **Tree Wind.** Remove any older "Windswept" SKSE plugin (`K747_LodWind.dll`) and its loose `Lighting.hlsl`/`Utility.hlsl` first, or Tree Wind will not run (per the agent's read of the page).
- **3D grass with grass LOD.** Needs the NGIO cache *before* DynDOLOD. Grass-heavy areas cost CPU; Grass Optimizations helps.
- **Lux and 202X.** 202X states it is "compatible with Lux".
- **Assorted Mesh Fixes.** Contains a DynDOLOD folder and a BOS `_SWAP.ini`. Harmless; let it win against vanilla meshes.
- **Upscaling vs other upscalers.** CS lists PureDark Upscaler as incompatible. Do not add OptiScaler or a separate DLSS mod on top of CS Upscaling.

---

## 4. Community Shaders 2.0.1 add-ons, DLSS and frame generation

**Worth adding for a "most gorgeous" build:**
- **SSGI**: indirect bounce light; RWR ships an override for it.
- **Skylighting**: sky occlusion; RWR builds its ambient lighting (DALC) around it.
- **Wetness Effects**: RWR ships an override for it.
- **Terrain Variation**: anti-tiling.
- **Terrain Blending**: terrain-to-mesh blending.
- **Terrain Helper**: needed for terrain parallax under CS.
- **Tree Wind**: wind on LOD trees.
- **Grass Optimizations**.
- Optional extras: **Physical Sky** (0.2.0: early version number, treat as experimental), **Post Processing** and **Exponential Height Fog**. Test these one at a time against RWR, since they overlap a weather mod's job.

Skip for now:
- **HDR** (179371): only if the laptop panel and Windows HDR are on.
- **Effects 11** (192760): for ENB-style presets; not needed.
- **Hair Specular** and **Advanced Skin**: character-side, later stage.

**DLSS and frame generation, verified from the Upscaling 1.4.0 manifest (file 758189):**
- Upscalers:
  - **DLSS 4 Super Resolution / DLAA**: `Shaders/Upscaling/Streamline/nvngx_dlss.dll` (≈54.8 MB)
  - **FSR 3.1**
  - XeSS was removed; the author refuses to support it.
- **NVIDIA Streamline DLLs are shipped in the archive:**
  - `sl.interposer.dll`, `sl.common.dll`, `sl.dlss.dll`, `sl.reflex.dll`, `sl.pcl.dll`
  - license texts for DLSS and Reflex
  - So it does rely on Streamline, and Reflex is included (changelog: "integrate Streamline Reflex controls").
- **Frame generation is AMD FSR 3 Frame Generation only:**
  - DLLs: `amd_fidelityfx_framegeneration_dx12.dll` and `amd_fidelityfx_loader_dx12.dll`.
  - **No `nvngx_dlssg.dll`**, so no DLSS Frame Generation.
  - The page says FG "only applies to refresh rates at or above 120hz".
  - FG requires Windowed or Borderless mode, plus SSE Display Tweaks for high framerates and vsync.
  - Defaults are Quality upscaling with FG **on**.
- **RTX Spark specifics, all inferred and untested:**
  - These DLLs are x64 and the game runs under Prism, so Streamline and DLSS load in an emulated process. That NGX works there is consistent with this project's War Thunder NR result, but it is **not tested for Skyrim**.
  - Streamline's interposer hooks DXGI/D3D; under emulation that is a fresh risk point. Test Upscaling on its own first, with Crash Logger.
  - At ~60% GPU for vanilla Ultra at 60 fps, **DLAA or DLSS Quality without FG** is probably the best-looking choice. FG only engages at ≥120 Hz, and the panel refresh rate is not known here.
  > **Since measured (stage 3, `2a45dc2`, and §6):** Streamline, DLSS and AMD FG all run under Prism. The panel runs at 119 Hz (EDID range 24–120 Hz), and FG engages with the settings recorded in `docs/rtx/RESULTS.md`. Windows' Dynamic refresh rate must be off, or games see 60 Hz.

---

## 5. Open questions and risks (inferred items marked)

1. **CS 2.0.0 add-ons on CS 2.0.1.**
   - The add-on files say "for CS 2.0.0"; the 2.0.1 release audit says no version bump was needed.
   - The CS FAQ warns against mixing component versions.
   - Check the CS menu for mismatch warnings after the first launch.
2. **Real Weathers Remastered vs CS 2.0's "Scenemanager, unified presets and UI rework".**
   - That is a breaking change in CS 2.0.0. RWR 2.1.0 (2026-07) predates it.
   - RWR uses the Overrides JSON system, which its author says is "generally compatible between CS releases", but this is **unverified for 2.0**.
   - Fallback: Cathedral Weathers 398809.
   - RWR is also young (~18k unique downloads) compared with Cathedral (~1.2M).
   > **Answered 2026-12-02: it is not compatible as shipped.** CS 2.0.1 no longer reads the old `Overrides\RealWeathers_*.json` files; it shows "Feature issues: 1", and RWR's feature tuning is silently ignored. Fix applied: five of the six files were moved into a **Baseline preset pack** at `Presets/RealWeathers/Baseline/`, with a manifest written to the format in the CS 2.0.1 source. The pack is then enabled in the CS menu (Presets → **Baseline** chip). The sixth file (HDR at 203 nits, which the author calls experimental) was left out; the originals are kept in `%USERPROFILE%\src\rwr-overrides-original\`. See §6.
3. **202X Complex Terrain Parallax under CS.** No CS statement on its page (last update 2022). Works through Terrain Helper *(inferred)*. Test it before running DynDOLOD, because terrain parallax changes what xLODGen should bake.
4. **Happy Little Trees is old** (2.03 from 2022, update from 2023), though its 3D LOD add-on is from 2025. Chosen because Tree Wind's page names it. **Not compared** against Myrkvior, Aspens Ablaze or Enhanced Vanilla Trees.
5. **Lux requirements and FOMOD status not fully verified** (manifest truncated). Lux Orbis/Via for exteriors were not researched.
   > **Corrected 2026-12-02 (applied on the laptop):** this plan missed two **hard** requirements. `Lux.esp` (7.0 and 7.1) lists `Lux - Resources.esp` as a master, and it is not in the Lux archive. Launching without it crashes at load. Lux's page names the **Lux resource pack** (the "No ENB light" variant for CS, about 600 MB, plus its small plugin update) and the **Lux patch hub** (about 290 MB; its installer picked patches for CC fish, Saints and Seducers, and Water for ENB). See §6.
6. **DynDOLOD DLL NG on 1.6.1170.**
   - Inferred from the "1.6.x" / historic "1.6.11xx" file labels; not read from the current description.
   - PapyrusUtil as a requirement is inferred from DynDOLOD docs, not checked here.
7. **xLODGen latest version unverified** (search snippet says beta 132). Download only from the official Step thread or dyndolod.info links.
8. **Prism and desktop tools.**
   - DynDOLOD, TexGen, xLODGen and PGPatcher are x64 Windows apps and will run emulated under Prism. Expect slow LOD generation, possibly hours, at no extra risk to the game *(inferred)*.
   - TexGen/DynDOLOD render with D3D, and how that behaves on the N1X under Prism is **untested**.
9. **NGIO 2.3.1 was uploaded today (2026-12-02).** Very fresh. If it misbehaves, the previous NG build is in its files tab (not looked up).
10. **NAT.ENB III removed.** Any guide or collection that depends on it (NAT.CS III, several CS presets) cannot be reproduced from Nexus today.
11. **Disk.**
    - 202X ≈ 26 GB + Water for ENB 0.7 GB + Lux 0.3 GB + HLT 0.3 GB + 3D Landscapes 0.4 GB + RWR 0.24 GB + Terrain Parallax 1.4 GB.
    - Plus DynDOLOD, xLODGen and PGPatcher output, often 5–15 GB *(inferred)*.
    - Plus Vortex's download cache, which keeps a second copy of every archive.
12. **Not researched:**
    - Particle-light mods (e.g. ENB Light) with CS's Light Limit Fix.
    - Simplicity of Sea, which search results attributed to CS docs; id not looked up.
    - Snow and PBR texture packs. A PBR pass via PGPatcher is a later-stage option.

---

## 6. Applied on the laptop, 2026-12-02 and 2026-12-03 (main session)

Batches 1–2 of this plan are installed: the CS add-ons, Assorted Mesh Fixes, Real Weathers + Smoother Skies, Lux, Water for ENB, Happy Little Trees and the DrJacopo/Cathedral 3D grass. **Still to do:** batch 3 (Skyrim 202X, about 26 GB), batch 4 (LOD: PGPatcher, xLODGen, TexGen, DynDOLOD) and the grass-cache check.

### What the plan got wrong or missed
- **Lux needs two more mods** (§5 item 5): the resource pack (No ENB light) with its plugin update, and the patch hub.
- **Real Weathers' CS overrides are dead under CS 2.0.1** until converted to a Baseline preset pack (§5 item 2).
- **Vortex conflict rules** that had to be set by hand (each pair: the first loads **after** the second):
  | Loads after | Over | Why |
  |---|---|---|
  | Lux (main plugin update) | Lux (main) | 7.1's `Lux.esp` replaces 7.0's |
  | Lux (main) | Assorted Mesh Fixes | Lux's author: Lux overwrites everything except its own patches |
  | Updated Lux - Resources plugin | Lux resource pack (No ENB light) | the update replaces the pack's plugin |
  | Happy Little Trees | Assorted Mesh Fixes | HLT replaces the whole tree models |
  | HLT Patch (2.05) | Happy Little Trees, Assorted Mesh Fixes | the patch updates HLT |
  | DrJacopo's 3D Grass Library | Cathedral - 3D Landscapes | library is newer (16.53 vs 16.41). Our reasoning, not the author's |
  
  Checked afterwards by hash: the deployed `Lux.esp` is 7.1 and `Lux - Resources.esp` is the updated plugin. All 18 enabled plugins have their masters loaded, in order.
- **Vortex's "Address Library requires SKSE 2.3.1" warning is a false alarm** on a 1.6.1170 downgrade. Vortex reads "1.7.104" from the mod name, but the All-in-One package ships the 1.6.1170 database (`versionlib-1-6-1170-0.bin`). Its "Enable this version" button would switch on SKSE 2.3.1, which cannot load on this exe. Hide the warning; **never enable SKSE 2.3.1**.

### Performance tuning at 3270x2180 (CS 2.0.1, DLSS + AMD FG, Helgen outdoors)
Read from CS's F10 overlay in F12 screenshots, same save and spot unless noted. These are overlay readings, not a frame-time capture.

| Setting | Real fps | With FG | DLSS upscale | Present (CPU waiting on GPU) | Shadows ("Utility") |
|---|---|---|---|---|---|
| Preset M (CS "Default"), 7 shots | about 28–31 | — | 8.4–11.7 ms, about 10.6 avg | — | — |
| **Preset K**, 5 shots | about 31 | about 63 | 6.1–6.9 ms, about 6.7 avg | about 14 ms | about 6 ms |
| Preset K at **2560x1600** (right save) | 42.7–53.0, about 50 | 85–106, about 99 | 2.2–2.8 ms | 1.2–3.5 ms | 7.5–8.4 ms, about 3,400 draw calls |

- **DLSS Model Preset: K, not "Default".** Default picks Preset M, the newest and most expensive model: it cost about 4 ms more per frame and swung about 3.3 ms frame to frame (K: about 0.8 ms). Set it in CS → Upscaling, **click Save**, restart the game.
- **Resolution is the biggest lever.** At 2560x1600 the GPU stops being the limit (Present falls to about 1–3 ms). The one dip (42.7 fps) coincided with the overlay's unattributed "Other" row at 12.4 ms while shader rows held steady, which points to the CPU side, i.e. game code under Prism. That is an inference, not a measurement.
- **2560x1706 is not offered** by the driver (modes: 1920x1080/1200/1440, 2048x1536, 2560x1440, 2560x1600, 3270x2180). In borderless mode the Windows desktop resolution must match `iSize`, so a lower game resolution means changing Windows too.
- **AGB chose full 3270x2180** (no black bars) and to recover speed through shadows. Test in progress: `fShadowDistance` 10000 → 6000, baseline the Preset K row above. Next lever if needed: `iShadowMapResolution` 4096 → 2048.
- **Editing `SkyrimPrefs.ini`:** only with the game closed (Skyrim rewrites it on exit), and in all three copies (`SkyrimPrefs.ini`, `.ini.base`, `.ini.baked`), because Vortex rebuilds the file from its copies. Edit byte-exact: Git Bash `sed -i` strips the CRLF line endings. Originals: `%USERPROFILE%\src\skyrim-ini-backup-20261202-211525\`.
