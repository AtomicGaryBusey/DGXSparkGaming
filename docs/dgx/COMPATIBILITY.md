# DGX Spark: compatibility guidelines, other clients, display

> Part of the DGX Spark deep dive. Moved verbatim from the top-level `README.md` on
> 2026-12-01, when the README became a two-platform overview. Nothing below was reworded
> in the move; dates in it are the dates things were found.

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
  ([why](PROTON.md#why-the-arm64-build-loses-dlss-diagnosed-on-this-rig-2026-09-05)). On a 273 GB/s part that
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
  [Cyberpunk row](RESULTS.md#tested-by-agb) in this log was recorded at that resolution.
- **DLSS upscaling helps**: render at a lower internal resolution, output at native — the right lever
  on a 273 GB/s part. See [Why DLSS 4 Matters](RESULTS.md#why-dlss-4-matters).
