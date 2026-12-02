# Skyrim Special Edition: downgrade to 1.6.1170 (RTX Spark, 2026-12-02)

Stage 2 of the modding build needs a game version that the SKSE plugins support. The baseline
([`../2026-12-01-skyrimse-vanilla-baseline/`](../2026-12-01-skyrimse-vanilla-baseline/)) ran
**1.7.104**. Engine Fixes, which Community Shaders requires, has no release for 1.7.104: 7.0.20
targets 1.6.1170, and the 7.0.21 beta targets only 1.7.99. AGB chose to downgrade. **Every later
stage runs on 1.6.1170, so it is not directly comparable with the 1.7.104 baseline** unless the
baseline is re-run on 1.6.1170.

## How

Steam's own depot downloader (the `steam://open/console` console, AGB typing), using the
1.6.1170 manifests:

| depot | manifest | files | contents |
|---|---|---|---|
| 489831 | 8442952117333549665 | 19 | Creation Club content, meshes, sounds, voices |
| 489832 | 8042843504692938467 | 26 | masters (`Skyrim.esm`, DLC `.esm`), textures, launcher, ini presets |
| 489833 | 1914580699073641964 | 1 | `SkyrimSE.exe` |

The downloads landed in `Steam\steamapps\content\app_489830\depot_N\` and were copied over the
install with `robocopy /E` (0 failures). Then **all 46 files were checked against the depot
copies by SHA-256: 0 mismatches.**

## Result

- `SkyrimSE.exe` **1.6.1170.0**, sha256
  `C434208894F07F604B852F29B8EDC3A58C4DE63DE783373733E72B2B73F33BE9` (37,157,144 bytes).
- Before: 1.7.104.0, sha256 `846EFCCF0C1374D71F892907F46549560F2FCB0A75CB87A3EED438BAA0F1402F`,
  the baseline's hash. That exe and `SkyrimSELauncher.exe` (sha256 `9204F00B…271B`) are backed up
  outside the repo in `%USERPROFILE%\SkyrimSE-1.7.104-backup\`.
- **1.7.104-only files left behind:** none from the game itself. The only installed files absent
  from the depots were SKSE 2.3.1 (deployed by Vortex; Vortex swapped it for 2.2.6, see below) and
  a 22-byte `Debug.log`.
- Prism readout afterwards: `(none: Prism defaults)   [other layers kept: HIGHDPIAWARE]`, as
  before. The flags are keyed by path, so the new exe keeps them.

## Keeping it

- Steam's `appmanifest_489830.acf` still says build 24914197 (1.7.104), with
  `AutoUpdateBehavior` 1 ("only update this game when I launch it"). Steam does not know the files
  changed, so it does not re-download them. A Steam **Verify integrity** would undo the
  downgrade, and so may launching from Steam after Bethesda ships a newer build. Launch through
  `skse64_loader.exe` (Vortex's play button), not Steam.

## Mods afterwards (Vortex, driven through the Nexus MCP bridge)

- SKSE 2.3.1 disabled; **SKSE 2.2.6** (Nexus file 462377, scan "cleared") installed, enabled and
  deployed: `skse64_1_6_1170.dll` and `skse64_loader.exe` at version 2.2.6 in the game folder.
- Address Library v13 AIO contains `versionlib-1-6-1170-0.bin`. Crash Logger 1.27.0 installed.
- Engine Fixes 7.0.20 stopped at its FOMOD (a single choice, 1.6.1170 marked Recommended), which
  needs a click in Vortex. The rest of the queue is behind it.

Nothing here is a performance claim. The first SKSE launch on 1.6.1170 has not happened yet.
