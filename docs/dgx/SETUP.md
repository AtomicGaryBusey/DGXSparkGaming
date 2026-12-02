# DGX Spark: stack, status and setup

> Part of the DGX Spark deep dive. Moved verbatim from the top-level `README.md` on
> 2026-12-01, when the README became a two-platform overview. Nothing below was reworded
> in the move; dates in it are the dates things were found.

## Status

| Component | Status | Version (as of 2026-09-05) |
|-----------|--------|---------|
| NVIDIA driver | Verified | 580.173.02 open kernel — a *chosen* baseline, not a ceiling; 610.57.04 is available for GB10, see [Driver Branch Policy](#driver-branch-policy) |
| Vulkan (modeset=1) | Verified | Vulkan 1.4.312 / NVIDIA GB10 |
| FEX-Emu | Installed | `fex-emu-armv8.4` 2607 + `fex-emu-wine` 2608 (PPA) |
| Steam | Installed + Launched | client auto-updated 2026-09-05 |
| Box64 | Installed | **v0.4.4** (Dynarec, armv9.2-a) |
| Proton | Configured | **11.0-2c x86-64** — the one to use. 11.0-2c ARM64 installed but **unusable** (no aarch64 Steam client); 10.0-4b as fallback. See [Which Proton](PROTON.md#which-proton-on-arm64) |
| DLSS | Working | **DLSS 4 + MFG**. DLSS 5: host problem **solved** (self-built OptiScaler runs stably on GB10, ReShade deadlock gone) but **NR does not work either way** — post-SR it is inert, pre-SR it hangs the game. Both branches tested cleanly, reproduced twice each. See [the correction](DLSS5.md#optiscaler-runs-on-gb10--but-nr-does-not-apply-per-frame-2026-09-07) |

> This table is the **reference configuration** proven on the DGX Sparks (target versions). For
> the live bring-up state of a given machine, run the [Prerequisites Checklist](#prerequisites-checklist).

## Stack Currency (2026-09-05)

Every layer re-checked against upstream on **5 Sep 2026**. "Latest" is not automatically "take it" —
the driver row is a deliberate hold.

| Layer | Running here | Latest upstream | Action |
|-------|--------------|-----------------|--------|
| NVIDIA driver | 580.173.02 (open kernel) | 610.57.04 (new-feature) / 595.99.02 (production) | **610.57.04 IS available for GB10** in NVIDIA's sbsa repo as `nvidia-open`. Staying on 580 deliberately (known-good baseline); nothing newer buys DLSS 5. See [Driver Branch Policy](#driver-branch-policy) |
| NVIDIA HWE kernel | 6.17.0-1032-nvidia | same | Updated 2026-09-05, **rebooted and verified live 2026-09-06**; `linux-modules-nvidia-580-open` bumped in lockstep and the GPU came up clean |
| FEX-Emu | `fex-emu-armv8.4` 2607 + `fex-emu-wine` 2608 | FEX-2608 | PPA candidate = installed. `armv8.4` is the highest PPA variant and is the right one for ARMv9.2 Cortex-X925 |
| Box64 | **v0.4.4** (was v0.4.3) | v0.4.4 (2026-08-02) | Rebuilt from source 2026-09-05. A `v0.4.5-1` git tag exists but is **not** a published release — don't chase it |
| Proton | **11.0-2c x86-64** (+ 11.0-2c ARM64, 10.0-4b) | 11.0-2 (2026-08-21) | Bundles FEX-2607, DXVK 2.7.1, VKD3D-Proton 3.0a, dxvk-nvapi 0.9.2. Installed 2026-09-05; Experimental retained |
| Steam client | auto-updated 2026-09-05 | — | Self-updates on launch (~460 MB after a long gap) |
| DLSS | **4 + Multi-Frame Generation** | DLSS 5 (2026-09-03) | **No supported path.** The host problem is solved — a self-built OptiScaler runs on GB10 under FEX and the ReShade deadlock is gone — but **NR itself does not reach the image**: 2 dispatches, 124 rejected scan candidates, no visual change. See [the correction](DLSS5.md#optiscaler-runs-on-gb10--but-nr-does-not-apply-per-frame-2026-09-07) |

### Driver Branch Policy

> **⚠️ CORRECTED 2026-09-05.** This section previously said *"NVIDIA's sbsa repo offers 580.65.06 →
> 580.178.04 and nothing newer"* and told you to stay on 580. **That was wrong** — see
> [B2](DLSS5.md#b2--gb10-is-pinned-to-the-580-branch--dead-this-was-our-error). The sbsa repo carries
> **590, 595 and 610 up to 610.57.04**. The error came from querying the *old* metapackage name;
> NVIDIA renamed `nvidia-driver-<N>-open` → **`nvidia-open`** from R590 on, so the old query returns
> nothing and reads like a ceiling.

**Current position: 580 is a defensible default, not a hard limit.**

- **What NVIDIA's own channel actually offers** — list it properly, and by the unsuffixed name:
  ```bash
  apt-cache madison nvidia-open | grep sbsa     # 610.57.04, 595.x, 590.x, 580.x
  ```
- **A 610 upgrade is mechanically clean on this rig** — prebuilt open modules exist for the running
  kernel, no DKMS, Secure Boot stays enabled:
  ```bash
  apt-cache policy linux-modules-nvidia-610-open-nvidia-hwe-24.04    # Candidate: 6.17.0-1032.32
  ```
  The messy route in the widely-linked forum thread (purge the 580 stack, disable Secure Boot) is
  **not** necessary — that was one user's NVIDIA-repo path, trust level 1, no staff endorsement.
- **The remaining risk is validation, not packaging.** An NVIDIA staff post (2026-03-12) warned
  *"driver 590 and hwe kernels are not yet supported on the Spark"*, and one user hit a frozen
  desktop on 590 — recovered by `apt` downgrade **over SSH, not a reflash**. Earlier revisions here
  said "bricked"; that overstated it. Keep SSH access open and you have an escape hatch.
- **Why stay on 580 anyway?** Because nothing in a newer branch buys DLSS 5 (that needs 616+, which
  does not exist for Linux) and this rig's whole value is a *known-good* baseline. Upgrade
  deliberately, to test Vulkan/gaming performance — not by accident.
- `apt upgrade` moving *within* 580 is routine. Check before confirming:
  ```bash
  apt list --upgradable 2>/dev/null | grep -iE 'nvidia|linux-'
  ```
  Kernel bumps are fine when `linux-image-nvidia-hwe-24.04` and
  `linux-modules-nvidia-580-open-nvidia-hwe-24.04` move **together** — that is what keeps the module
  matched to the kernel. If only one of the two shows up, hold both until the other lands.

### RootFS driver drift (re-sync after every host driver bump)

**This one is silent and easy to miss.** The FEX RootFS carries its own copy of the *x86_64 and
i386* NVIDIA userspace libs — that is how Proton finds `libGLX_nvidia.so.0` and the NGX/DLSS DLLs.
Those copies are made once, by hand, in Step 2. When `apt` later bumps the **host aarch64** driver,
nothing updates the RootFS copies, so the x86 GL/NGX libs Proton loads drift out of sync with the
running kernel driver.

Found on this rig 2026-09-05: host at **580.173.02**, RootFS still at **580.159.03** — a drift
introduced by a routine `apt upgrade` some time after the June bring-up.

Check:
```bash
RF=~/.fex-emu/RootFS/Ubuntu_24_04
cat /sys/module/nvidia/version                                        # host
ls $RF/lib/x86_64-linux-gnu/ | grep -E 'libnvidia-glcore\.so\.[0-9]'  # RootFS — must match
```

Re-sync (same commands as Step 2's manual fix; no sudo needed):
```bash
RF=~/.fex-emu/RootFS/Ubuntu_24_04; ver=$(cat /sys/module/nvidia/version)
cd ~ && wget "https://download.nvidia.com/XFree86/Linux-x86_64/$ver/NVIDIA-Linux-x86_64-$ver.run"
sh NVIDIA-Linux-x86_64-$ver.run -x && cd NVIDIA-Linux-x86_64-$ver
mkdir -p "$RF/usr/lib/x86_64-linux-gnu/nvidia/wine" && cp -f ./*.dll "$_"
for d in *.so.$ver; do cp -f "$d" "$RF/lib/x86_64-linux-gnu/$d"; b=$(echo "$d"|cut -d. -f1-2); \
  (cd "$RF/lib/x86_64-linux-gnu"; ln -sf "$d" "$b.0"; ln -sf "$d" "$b.1"; ln -sf "$d" "$b.2"); done
cd 32; for d in *.so.$ver; do cp -f "$d" "$RF/lib/i386-linux-gnu/$d"; b=$(echo "$d"|cut -d. -f1-2); \
  (cd "$RF/lib/i386-linux-gnu"; ln -sf "$d" "$b.0"; ln -sf "$d" "$b.1"; ln -sf "$d" "$b.2"); done
```

Then delete the superseded version's blobs. Repointing the `.0/.1/.2` symlinks orphans the old
`.so.<oldver>` files, and they are **~1.2 GB per stale version** — which matters on the ZGX Nano's
1 TB drive:
```bash
find $RF/lib/x86_64-linux-gnu $RF/lib/i386-linux-gnu -maxdepth 1 -name "*.so.<oldver>" -delete
find $RF/lib/x86_64-linux-gnu $RF/lib/i386-linux-gnu -maxdepth 1 -xtype l   # must print nothing
```

## System Info

The DGX Spark is a **fixed hardware platform**: every unit, from every vendor, is the same
GB10 Grace Blackwell superchip with 128 GB of unified memory at 273 GB/s, running NVIDIA DGX OS.
Only storage capacity, chassis and branding vary. **So every compatibility finding in this
document applies to every DGX Spark**, not just to this rig — which is a stronger claim than a
normal compatibility list can make, and the reason these results are worth publishing.

> **Full specifications, the DGX Spark vs HP ZGX Nano G1n comparison matrix, what does and does
> not carry over to the RTX Spark, and known hardware gotchas live in
> [`docs/SPARK-PLATFORM.md`](../SPARK-PLATFORM.md).** That file is the single source of truth
> for hardware facts; this section deliberately does not repeat them.

> **Gaming-relevant difference — now tested (2026-09-05):** the ZGX Nano exposes **DisplayPort
> 1.4a** over USB-C alt mode, whereas the DGX Spark's only video-out used here was HDMI 2.1a. This
> rig turns out to be running on the **USB-C DP path already** (`xrandr` reports the sole connected
> output as `USB-C-2`). **It did not lift the ceiling: 5120×1440 still tops out at 120 Hz.** DP 1.4a
> lacks the bandwidth for 5120×1440 @ 240 Hz without **DSC**, and NVIDIA's Linux driver does not
> implement DSC — so the limit is the same on both video-outs, for the same reason. See
> [Display Notes](COMPATIBILITY.md#display-notes).

**This test rig (HP ZGX Nano G1n, 1 TB):**
- **Display:** Samsung Odyssey G9 OLED (5120×1440 @ 120 Hz) via **USB-C DisplayPort alt mode** (X11 output `USB-C-2`) — *not* HDMI, contrary to earlier revisions of this doc
- **OS:** Ubuntu 24.04.4 LTS (Noble Numbat) / DGX OS
- **Driver:** NVIDIA 580.173.02 (open kernel), CUDA 13.0 — *was 580.159.03 at bring-up; see [RootFS driver drift](#rootfs-driver-drift-re-sync-after-every-host-driver-bump)*
- **Kernel:** 6.17.0-1032-nvidia (installed 2026-09-05; 1031 until reboot)
- **Storage:** 1 TB NVMe (~931 GiB usable) — notably smaller than the 4 TB DGX Sparks; game library size is the main practical constraint here

## Architecture

Steam and x86 games run through translation layers on ARM64:

```
Windows Game (x86_64 .exe)
  → Proton 11.0 / Wine  (Win32/DX → Linux/Vulkan)
    → DXVK 2.7.1 (DX9/10/11)  or  VKD3D-Proton 3.0a (DX12)
      → FEX-Emu 2607 or Box64 v0.4.4  (x86_64 → ARM64 JIT translation)
        → Native ARM64 NVIDIA Vulkan driver 580.173.02 (GPU runs natively)
```

GPU shaders run natively — only CPU-side code is translated. Component versions above are the
current ones on this rig; see [Stack Currency](#stack-currency-2026-09-05) for what is latest
upstream and why the driver is deliberately held back.

## Prerequisites Checklist

Run these checks to see what a machine still needs before it can run games. Each row links to
the detailed install/fix in **Setup Steps** below. A factory DGX OS box ships with the NVIDIA
driver, CUDA, and the NVIDIA Vulkan ICD already present — but the entire x86 translation stack
(modeset, FEX-Emu, Box64, Steam, Proton) must be installed by hand.

> **Run `tools/check-stack.sh` instead of doing this by hand** — it performs every row below plus
> the two traps that are invisible to the naive checks (RootFS driver drift, missing Proton
> runtimes), and exits 0 only when everything passes. The table is kept for reference and for
> understanding *what* is being asserted.
>
> ```bash
> ./tools/check-stack.sh
> ```

| # | Prerequisite | Verify command | Pass condition | Fix |
|---|--------------|----------------|----------------|-----|
| 1 | NVIDIA driver (open kernel) | `cat /sys/module/nvidia/version` | prints `580.x` — a *chosen* baseline (DGX OS requires R580), **not** a repo ceiling; see [Driver Branch Policy](#driver-branch-policy) | pre-installed on DGX OS |
| 2 | CUDA toolkit | `nvcc --version` | `release 13.0` (or newer) | pre-installed on DGX OS |
| 3 | NVIDIA Vulkan ICD | `ls /usr/share/vulkan/icd.d/nvidia_icd.json` | file exists | ships with driver |
| 4 | `nvidia-drm modeset=1` | `ls -d /sys/class/drm/card*-*` | at least one **connector** listed | Step 1 (reboot) |
| 5 | vulkan-tools | `vulkaninfo --summary \| grep deviceName` | shows `NVIDIA GB10` (not just llvmpipe) | Step 1 — `sudo apt install vulkan-tools` |
| 6 | user in `video`+`render` | `id -nG \| grep -ow 'video\|render'` | both printed | Step 1 — `sudo usermod -aG video,render $USER` |
| 7 | FEX-Emu | `command -v FEXBash && dpkg-query -W -f='${Version}\n' fex-emu-armv8.4` | path + version (e.g. `2607-1~n`) | Step 2 (autoinstaller) |
| 8 | FEX RootFS + GPU thunk config | `ls ~/.fex-emu/Config.json && test -x ~/.fex-emu/RootFS/Ubuntu_24_04/usr/bin/bash` | both succeed | Step 2 |
| 9 | Steam (under FEX) | `command -v steam` | path printed | Step 2 |
| 10 | Box64 | `box64 --version` | prints `Box64 ... with Dynarec` | Step 3 |
| 11 | x86 binfmt handlers | `ls /proc/sys/fs/binfmt_misc/ \| grep -iE 'box64\|FEX'` | at least one handler | registered by Steps 2–3 |
| 12 | Proton 11.0 x86-64 | `ls ~/.local/share/Steam/steamapps/common/"Proton 11.0"/proton` | file exists | [Step 4](#step-4-configure-steam-for-gaming) |
| 13 | Each Proton's **runtime** | `grep require_tool_appid <proton>/toolmanifest.vdf` → that appid installed | `StateFlags "4"` in its appmanifest | Step 4 — Steam does *not* auto-install it |
| 14 | RootFS ↔ host driver in sync | `cat /sys/module/nvidia/version` vs `ls ~/.fex-emu/RootFS/Ubuntu_24_04/lib/x86_64-linux-gnu/ \| grep libnvidia-glcore` | **versions match** | `tools/sync-rootfs-nvidia.sh` |

> **Three of these commands were wrong until 2026-09-05** — worth knowing if you copied them earlier:
> - **#4** used `cat /sys/module/nvidia_drm/parameters/modeset`. That file is mode `0400` (root-only),
>   so a normal user gets *Permission denied*, not `Y`. DRM connectors only exist when modeset took
>   effect, so listing them is an equivalent check that works unprivileged.
> - **#7** used `FEXInterpreter --version`. FEX has **no `--version` flag** — it treats the argument
>   as a program to execute and prints `--version: command not found`, **exiting 0**, so the
>   documented "prints a version" pass condition silently passed on a broken check. (FEX-2608 also
>   deprecated the `FEXInterpreter` binary in favour of `FEX`.) Ask dpkg instead.
> - **#12** asserted "Proton 10.0 selectable" via the Settings → Compatibility dropdown — the exact
>   CEF widget that trips the `steamwebhelper` crash. Check the filesystem instead.

### Status on the test rig (HP ZGX Nano G1n — 2026-06-18)

Freshly provisioned. Base NVIDIA stack present; **the gaming stack is not yet installed.**

| Prereq | State | Prereq | State |
|--------|-------|--------|-------|
| 1 · NVIDIA driver | ✅ 580.159.03 | 7 · FEX-Emu | ✅ 2605~n (+wine) |
| 2 · CUDA | ✅ 13.0 | 8 · FEX RootFS/Config | ✅ Ubuntu 24.04 + thunks |
| 3 · NVIDIA Vulkan ICD | ✅ present | 9 · Steam | ✅ 1.0.0.81 (ARM64-patched) |
| 4 · modeset=1 | ✅ live (DRM card1) | 10 · Box64 | ✅ v0.4.3 (Dynarec) |
| 5 · vulkan-tools | ✅ GB10 via Vulkan 1.4 | 11 · x86 binfmt | ✅ box64+box32 enabled |
| 6 · video/render groups | ✅ both active | 12 · Proton | ✅ Steam Play working (Experimental) |

**Bring-up COMPLETE (2026-06-18).** All layers verified end-to-end: **Half-Life 2 ran great at
full ultrawide on the GB10 *via Proton*** (DX9 → DXVK; confirmed by the `compatdata/220` prefix —
not the native Linux build). Vulkan graphics live; FEX + RootFS + NGX libs + ARM64-patched Steam;
Box64 v0.4.3 + binfmt; Steam UI signed in and **stable after the `steamwebhelper` crash-loop fix**
(Step 2 launch note — disable Chromium hardware accel in `Local State`).

Two known caveats on this unit:
1. **Proton version:** only **Proton Experimental** is installed and it's the working Steam Play
   default. Selecting **Proton 10.0** (or any non-Experimental) in Settings → Compatibility
   currently triggers the `steamwebhelper` crash (the flaky CEF dropdown), so it can't be picked
   via the GUI. Experimental works and is a near-superset of 10.0; the rest of this log's results
   were on 10.0, so note minor per-title Proton-version variance is possible. To force 10.0 later:
   `steam steam://install/<proton10_appid>` to download it GUI-free, then set
   `CompatToolMapping "0" → "name" "proton_10"` in `config.vdf` (with Steam closed).
2. **Steam UI** still crashes occasionally (known, not-yet-fully-fixed FEX/CEF interaction) — it
   recovers and **does not affect running games** (HL2 kept running through a UI crash). Launch a
   game and a UI hiccup won't interrupt it; minimize store/library browsing to reduce crashes.

### Update — 2026-09-05 (stack refresh)

| Prereq | Was (2026-06-18) | Now |
|--------|------------------|-----|
| 1 · NVIDIA driver | 580.159.03 | **580.173.02** (apt, still 580 branch) |
| — · NVIDIA HWE kernel | 6.17.0-1021 | **6.17.0-1032** — rebooted 2026-09-06, GPU healthy, `check-stack.sh` 19/19 |
| 7 · FEX-Emu | 2605~n | **2607** (`armv8.4`) + **2608** (`wine`) |
| 8 · FEX RootFS | NVIDIA libs @ 580.159.03 | **re-synced to 580.173.02**; 1.2 GB of orphaned 580.159.03 blobs removed |
| 9 · Steam | 1.0.0.81 | client auto-updated (~460 MB) |
| 10 · Box64 | v0.4.3 | **v0.4.4** (rebuilt from source) |
| 12 · Proton | Experimental only | **11.0 (x86-64), 11.0 (ARM64), 10.0-4** all installed |

Caveat 1 above is **resolved** — the Protons were installed via `steam://install/<appid>`, which
sidesteps the CEF Compatibility dropdown entirely (one Install confirmation click each; AppIDs in
[Which Proton on ARM64](PROTON.md#which-proton-on-arm64)). Caveat 2 (occasional Steam UI crashes) still
stands, and a related trap surfaced: **Steam silently swallows `steam://` URLs while its UI is still
on "Loading user data…"** — under FEX that can take several minutes after launch. Wait for the
library to render before firing them.

Full upstream-vs-installed comparison, and why the driver is deliberately held at 580, are in
[Stack Currency](#stack-currency-2026-09-05).

## Tools

Every script here needs **no sudo** and is safe to re-run (all bash except `appinfo.py`).
Beyond these, `.claude/hooks/` enforces the rules this project kept breaking and
`.claude/skills/log-result/` gates how a result gets written — see CLAUDE.md.

| Script | What it does | When to run it |
|--------|--------------|----------------|
| **`tools/check-stack.sh`** | Runs the whole [Prerequisites Checklist](#prerequisites-checklist) plus the traps the naive checks miss — RootFS↔host driver drift, and whether each installed Proton's required runtime is actually present. Read-only. Exits 0 only if everything passes. | First thing when diagnosing anything, and after **any** system change |
| **`tools/sync-rootfs-nvidia.sh`** | Detects a RootFS↔host NVIDIA driver mismatch, fetches the matching x86_64 `.run`, re-copies the 64/32-bit libs and NGX wine DLLs, repoints the `.0/.1/.2` symlinks, and prunes superseded blobs (~1.2 GB per stale version) — only when nothing still references them. Idempotent; no-ops when already in sync. | After **every** host driver bump. See [RootFS driver drift](#rootfs-driver-drift-re-sync-after-every-host-driver-bump) |
| **`tools/pick-test-game.sh`** | Finds the **smallest owned game** matching a render API, from Steam's own metadata — owned apps, real over-the-wire `download` sizes, and each title's declared launch options. Flags titles carrying a non-Windows depot. | Before installing anything to test a graphics hypothesis. It picked PEAK (1.45 GiB) over Shadow of the Tomb Raider (36 GB) — 25:1 |
| **`tools/setup-mingw.sh`** | Fetches mingw-w64 from **Ubuntu's official archive** and unpacks it to a local prefix. **No sudo, nothing installed system-wide.** | When you need to build Windows PE binaries to test something under FEX |
| **`tools/experiment.sh`** | Runs one controlled experiment end to end: refuses to start if the game is running, snapshots every foreign-owned config, applies `--set 'Section:Key=value'` edits (showing old → new), clears the evidence paths you name, waits and watches via `watch-run.sh`, then diffs the config again against the **armed** baseline so end-of-run drift means "what the game changed", not "what you set". Everything lands in `evidence/<name>-<stamp>/` with a report. | Any A/B or single-variable test. The `RunBeforeSR` experiment took three runs to get a clean attribution because two were silently contaminated by settings OptiScaler had persisted from the overlay |
| **`tools/safe-proc.sh`** | `list` / `wait` / `kill` processes by pattern **without ever matching yourself**. Reads `/proc/<pid>/cmdline`, filters by PID, excludes this script, its shell and its whole ancestor *and descendant* chain. | Any time you would reach for a full-command-line process match. Those match the shell running them — it happened 3x here, twice after a rule forbade it. A hook now blocks the bare forms |
| **`tools/appinfo.py`** | Binary VDF parser for Steam's `appinfo.vdf` — names, depots, real over-the-wire download sizes, launch options. Underpins `pick-test-game.sh`. | Any "what does Steam think about X" question, instead of guessing |
| **`tools/build-dlssnr-addon.sh`** | Builds the ReShade DLSS-5 NR add-on from source with clang-20 + xwin + DXC-under-box64. No sudo, nothing system-wide; upstream's `install-deps.sh` wants `apt-get` plus a remote script piped to root, which is declined. | When the NR add-on needs rebuilding. Its header documents four gotchas that each cost a build cycle (clang-18 cannot build it; `xwin splat` alone does nothing; ReShade bundles the exact ImGui it demands) |
| **`tools/capture-hang.sh`** | Snapshots a deadlocked game: wchan census for every thread of the game **and of wineserver**, plus `gdb thread apply all bt`. | When a game wedges. **Known limit, measured 2026-09-07:** under FEX every backtrace frame is an unsymbolizable JIT address — the wchan census is the useful half, the stacks are not |
| **`tools/watch-run.sh`** | Watches a running game and answers three questions per sample: is it alive (CPU **delta** from `/proc/<pid>/stat` — `ps` %CPU is a lifetime average and reports 228% for a hung process), is it hung (measured floor: live 9,000-18,000 ticks/15s vs deadlocked 10-23), and is the thing you care about happening (`--count 'label=grep pattern'` against a log). Identifies the game by **thread count**, not command line. | Every launch. This exact watcher was hand-written **ten times** on 2026-09-07 and got it wrong twice — once matching the agent's own shell, once the 1-thread `steam-launch-wrapper` |
| **`tools/config-snapshot.sh`** | `save <label>` / `diff <label>` over the config files other programs own — `OptiScaler.ini`, `UserSettings.json`, prefix `user.reg`, `localconfig.vdf`, `ReShade.ini`. Shows exactly what changed under you. | Around every experiment. OptiScaler rewrites its ini on exit, Cyberpunk turned Frame Generation back on by itself, Wine rewrites `user.reg` — each was found by accident, mid-run, after it had already invalidated a comparison |
| **`tools/wine-dll-loadtest.sh`** | Loads a Windows DLL under Wine/FEX inside `__try/__except` and reports the exception code, address, **owning module** and RVA. `998` = AV inside `DllMain`; `126` = missing dependency. Run it in the game's directory with the game's prefix. | Before guessing at a DLL that fails to initialise. Three wrong diagnoses and three 10-minute game launches preceded this tool; it found the real cause — a fault inside *Wine's* `MSVCP140.dll` — on the first run |
| **`tools/fix-steam-launcher.sh`** | Repairs the Steam desktop icon. Valve's `bin_steam.sh` runs `FEXBash $0 "$@"` — handing FEXBash a *script path* rather than `-c`, so the script is parsed by `dash`, which fails on `[[` and `function`, and Steam never starts. Installs a user-level `.desktop` override plus a `steam-fex` wrapper (deliberately not named `steam`: `~/.local/bin` is inherited into FEX and would recurse). No sudo; `--undo` reverts. | When the Steam icon does nothing. Also the reference for launching Steam by hand: `DISPLAY=:0 FEXBash -c steam` — **`:0`, not `:1`** |
| **`tools/build-optiscaler-nr.sh`** | Builds OptiScaler **with DLSS-5 Neural Rendering** from source on ARM64 — clang-20 + xwin + lld-link, replacing MSBuild entirely. Fetches submodules, applies 7 idempotent clang-portability patches, generates the case-sensitivity symlink shims, builds `detours.lib`, compiles 199 sources and links `OptiScaler.dll` + the `nvngx.dll_dlssnr.dll` forwarder. No sudo, no Visual Studio, **no prebuilt DLL from anyone**. | When you need an NR host that is **not** ReShade. Upstream OptiScaler has zero NR support; this builds a GPL-3.0 community fork whose libs were verified byte-identical to upstream first |
| **`tools/dlssnr-control-run.sh`** | Bisects the DLSS-5 NR injection chain against a game hang by arming one of four layers (`baseline` no ReShade / `reshade` no add-on / `probe` add-on with the pass off / `nr` full chain), then sampling `/proc/<pid>/stat` until it can call **HUNG** or **EXITED**. Layer selection is by file, never by Steam launch options — opening a game's Properties dialog crashes this rig's Steam. Process lookup goes through `safe-proc.sh`. | Before attributing any hang to the injection chain. The 2026-09-06 Cyberpunk deadlock was nearly written up as "the NR pass hangs the game" with **no baseline ever measured** |
| **`tools/fex-inject-tests.sh`** | Builds and runs the Windows-side injection tests under **both FEX and Box64**. Running both is the point — see the note below. | Before betting time or money on any injection-based route |
| **`tools/game-run.sh`** | Launches a game **inside a systemd cgroup scope** (Wine cannot reparent out of it — teardown is atomic), turns on `DXVK_HUD` + MangoHud CSV logging, records GPU telemetry alongside, and runs pre-flight checks: compat tool actually in use, shader-cache warmth, machine load. `DRY_RUN=1` for checks only. | **Every** test launch. Never launch by hand |
| **`tools/bench-ab.sh`** | A/B two Proton versions on one title and emit frametime statistics (avg, 1% low, median, p99). Discards the first run of each version automatically. | Any "version X feels faster" claim, before it goes in the table |

> **MangoHud under FEX — present, wiring verified, loading UNTESTED.** The FEX RootFS already ships
> both `MangoHud.x86_64.json` and `/usr/lib/x86_64-linux-gnu/mangohud/libMangoHud.so`, and the
> manifest points at it correctly — so the layer *should* be visible to an x86-64 game. It could not
> be confirmed by probing: `vulkaninfo` inside the guest emits no stdout under FEX (only the thunk's
> `Linking address …` chatter on stderr), so that check is **inconclusive, not negative**. The host
> aarch64 layer does enumerate (`VK_LAYER_MANGOHUD_overlay_aarch64`). `game-run.sh` therefore
> self-verifies: it reports the CSV sample count after each run, and warns explicitly if MangoHud
> produced nothing. **The first real game run is the test.** Fall back to `DXVK_HUD` on-screen
> numbers if it turns out the layer does not load.

> **Why `game-run.sh` exists.** Two of this project's worst self-inflicted failures came from
> hand-launching: a `timeout`-wrapped launch that killed the launcher but not the game (Wine
> reparented; the orphaned tree burned ~55% CPU and made the desktop crawl), and results recorded as
> "smooth"/"choppy" in a log whose whole purpose is performance comparison. Written rules did not
> prevent either — a cgroup and a CSV do. It earned itself on first use, catching that the ReShade
> test had actually run under Proton **Experimental**, not the version we believed.

> **Why every FEX test runs under Box64 too.** An early inline-hook test failed identically under
> both — which is what exposed it as *our* bug (a 12-byte patch clobbering its own jump target)
> rather than a translator defect. **When two unrelated JITs fail the same way, suspect the test.**
> That single discipline caught two false negatives in one night; the ReShade standalone result was
> the second.

```bash
./tools/check-stack.sh                    # full health check
DRY_RUN=1 ./tools/sync-rootfs-nvidia.sh   # show what a sync would do
./tools/sync-rootfs-nvidia.sh             # actually sync
```

`sync-rootfs-nvidia.sh` honours `FEX_ROOTFS`, `WORKDIR`, `DRY_RUN`, `PRUNE` and `KEEP_DOWNLOAD`;
`check-stack.sh` honours `STEAM_ROOT` and `FEX_ROOTFS`.

## Setup Steps

### Step 1: Fix Vulkan Support (requires reboot)

The DGX Spark ships with `nvidia-drm modeset=0` (compute-only default), which prevents Vulkan from initializing the GPU for graphics.

**Changes applied:**

1. Enabled nvidia-drm modesetting:
   ```bash
   sudo sed -i 's/options nvidia-drm modeset=0/options nvidia-drm modeset=1/' \
     /etc/modprobe.d/zz-nvidia-drm-override.conf
   ```

2. Rebuilt initramfs:
   ```bash
   sudo update-initramfs -u
   ```

3. Added user to GPU groups:
   ```bash
   sudo usermod -aG video,render $USER
   ```

4. Installed vulkan-tools for verification:
   ```bash
   sudo apt install -y vulkan-tools
   ```

**After reboot, verify with:**
```bash
vulkaninfo --summary
```
Should show `NVIDIA GB10` with Vulkan 1.4+ (not just `llvmpipe`).

### Step 2: Install FEX-Emu and Steam

Using the NVIDIA-endorsed FEX autoinstaller:
```bash
cd ~
git clone https://github.com/esullivan-nvidia/fex_autoinstall.git
cd fex_autoinstall
bash fex_autoinstall_poc.sh
```

This script handles:
- FEX PPA + `fex-emu-armv8.4` and `fex-emu-wine` packages
- Steam `.deb` from repo.steampowered.com
- FEX RootFS (Ubuntu 24.04 x86_64 sysroot)
- GPU thunking config (`~/.fex-emu/Config.json`) — Vulkan/GL calls bypass emulation
- AppArmor profiles for FEXBash and Steam
- x86_64 NVIDIA driver libs + DLSS DLLs copied into RootFS
- ARM64 patch applied to `/usr/lib/steam/bin_steam.sh`

> **⚠️ Autoinstaller is unreliable (hit on ZGX Nano, 2026-06-18) — root cause + reliable fix.**
> The script runs `FEXRootFSFetcher` from inside a `mktemp -d` working dir and has a
> `trap cleanup EXIT` that does `rm -rf "$TEMP_DIR"`. The RootFS download/extract does not persist
> to `~/.fex-emu/RootFS/`, so when the script exits the **extracted userland is deleted** — you're
> left with a RootFS dir that has the skeleton but **no `bash`, no `libc`, no `ld-linux`**. Then,
> because the dir is empty, the NVIDIA `.so` copy to `$rootfs/lib/x86_64-linux-gnu/` fails (no
> top-level `lib` symlink either), and `set -e` aborts — which also **silently skips the Steam
> ARM64 patch**. Net result: FEX, the fex/Steam `.deb`s, AppArmor, and the NGX wine DLLs install,
> but Steam won't launch — `FEXBash` reports *"Invalid or Unsupported elf file ... misconfigured
> x86-64 RootFS"* because the guest loader/bash are missing.
>
> **Reliable completion — run these manually after the script (no sudo except the Steam patch):**
> ```bash
> RF=~/.fex-emu/RootFS/Ubuntu_24_04
> ver=$(cat /sys/module/nvidia/version)
> # 1. Fetch a RootFS that actually persists (run from $HOME, NOT a temp dir):
> rm -rf "$RF"; cd ~ && FEXRootFSFetcher -y -x          # ~500 MB sqsh -> ~1.2 GB extracted
> #    Verify it took:  test -x "$RF/usr/bin/bash" && find "$RF" -name ld-linux-x86-64.so.2
> # 2. Copy the x86_64 + i386 NVIDIA driver libs into the RootFS (for DLSS/NGX):
> cd ~ && wget "https://download.nvidia.com/XFree86/Linux-x86_64/$ver/NVIDIA-Linux-x86_64-$ver.run"
> sh NVIDIA-Linux-x86_64-$ver.run -x && cd NVIDIA-Linux-x86_64-$ver
> mkdir -p "$RF/usr/lib/x86_64-linux-gnu/nvidia/wine" && cp -f ./*.dll "$_"
> for d in *.so.$ver; do cp -f "$d" "$RF/lib/x86_64-linux-gnu/$d"; b=$(echo "$d"|cut -d. -f1-2); \
>   (cd "$RF/lib/x86_64-linux-gnu"; ln -sf "$d" "$b.0"; ln -sf "$d" "$b.1"; ln -sf "$d" "$b.2"); done
> cd 32; for d in *.so.$ver; do cp -f "$d" "$RF/lib/i386-linux-gnu/$d"; b=$(echo "$d"|cut -d. -f1-2); \
>   (cd "$RF/lib/i386-linux-gnu"; ln -sf "$d" "$b.0"; ln -sf "$d" "$b.1"; ln -sf "$d" "$b.2"); done
> # 3. Apply the Steam ARM64 patch the script never reached:
> cd ~/fex_autoinstall && sudo patch -p1 /usr/lib/steam/bin_steam.sh < patch_steam_for_arm64.patch
> ```
> Verify the whole stack: `FEXBash -c 'uname -m'` → `x86_64` (proves the RootFS loads);
> `ls $RF/lib/x86_64-linux-gnu/libGLX_nvidia.so.0` (Proton `dlopen`s it to find the NGX/DLSS DLLs);
> `grep -c FEXBash /usr/lib/steam/bin_steam.sh` → ≥1.
>
> Harmless: `FEXBash` prints `Unknown configuration option 'X87StrictReducedPrecision' / 'ABILocalFlags'
> / 'ParanoidTSO'` — the shipped `Config.json` carries keys the current FEX build (2607) doesn't know; they're ignored.

**Launch Steam:**
```bash
DISPLAY=:1 setsid FEXBash -c steam &
```

> **Use `FEXBash -c steam`, not `FEXBash steam`.** Earlier revisions of this doc said the latter;
> it does not work — `FEXBash` treats a bare argument as a *script file* to run, so you get
> `/bin/sh: 0: cannot open steam: No such file`. The `-c` is required.

**The desktop / start-menu shortcut does not work on this rig** — always launch from a terminal.

> ### ⚠️ Closing the Steam window does not close Steam — and then it won't restart
>
> Hit on the ZGX Nano 2026-09-05. The UI stopped responding, the window was closed, and afterwards
> **clicking the start-menu icon did nothing at all** — no window, no error.
>
> Cause: closing the window left the client **and 15 `steamwebhelper` processes** running headless
> for 40 minutes. `~/.steam/steam.pid` still pointed at that live process, so every launch attempt
> found an existing instance, handed off to it, and returned silently. The backend was alive; it
> just had no UI.
>
> This is distinct from the **stale-pid trap** after a `kill -9` (noted in the hardware-accel section
> below): there the pid file points at a *dead* process. Here it points at a *live* one that will
> never show a window. Both look identical from the user's side — a launch that does nothing, so
> check which case you are in before assuming.
>
> **Diagnose:**
> ```bash
> ps -eo pid,etime,args | grep -E '[u]buntu12_(32|64)|[s]teamwebhelper'   # anything alive?
> p=$(cat ~/.steam/steam.pid); ps -p "$p" -o comm=                         # alive or stale?
> ```
>
> **Reliable relaunch** (works from either state — kills any survivors, clears the pid file, starts
> clean):
> ```bash
> pkill -f 'ubuntu12_32/steam'; pkill -f steamwebhelper; sleep 5
> pkill -9 -f 'ubuntu12_32/steam' 2>/dev/null
> rm -f ~/.steam/steam.pid ~/.local/share/Steam/.crash
> DISPLAY=:1 setsid FEXBash -c steam &
> ```
> Expect ~15–20 s to the first `steamwebhelper`, and up to a few minutes before the library renders.
> Never assume it failed until `ps -eo args | grep '[s]teamwebhelper -nocrashdialog'` stays empty.
>
> **Always verify Steam is really down before relaunching** — `pgrep -c -f steamwebhelper` is *not*
> a reliable check on its own, because a shell whose own command line contains the pattern matches
> itself (see [process hygiene](../../CLAUDE.md)). Use the bracketed `'[s]teamwebhelper'` form.

> ### ⚠️ Steam window "crashing and relaunching" and stealing focus — usually neither
>
> Hit 2026-09-05 while playing. The Steam window kept vanishing and reappearing, **pulling keyboard
> focus off the running game and off other windows**. It reads exactly like a crash-loop. It is not:
>
> - the client had been **up 19 minutes continuously** (no `Startup` lines in `console-linux.txt`),
> - **every `steamwebhelper` was the same age** as the client — nothing respawning,
> - `exit_code=8704` count unchanged.
>
> What the CEF log actually showed over those 20 minutes:
>
> ```
> 240  X error received
> 235  ChangeWindowAttributesRequest      ← Steam's CEF fighting the X server
>   1  _NET_WM_STATE_KEEP_ABOVE
> ```
>
> Steam's Chromium UI repeatedly fails to set window attributes under FEX and re-maps/raises its
> window, which yanks focus. **Check the restart log before believing a crash-loop** — the fixes are
> completely different.
>
> **The fix: don't run the CEF UI at all during play.**
> ```bash
> DISPLAY=:1 setsid FEXBash -c 'steam -no-browser -silent' &
> DISPLAY=:1 FEXBash -c 'steam -applaunch 220'      # launch by AppID
> ```
> `-no-browser` removes the entire Chromium UI — which is both the source of the X-error window churn
> *and* the thing that renders in software and makes the client sluggish. You lose the store and
> library views; game launching by AppID still works. On a box used for gaming rather than browsing,
> that is a good trade, and it sidesteps the crashy CEF dropdown as a bonus.

> **⚠️ Steam `steamwebhelper` crash-loop on first launch (hit on ZGX Nano, 2026-06-18).** Steam
> may open, then the window closes/reopens endlessly (and the desktop work-area/your terminal may
> shrink each cycle). Root cause: Steam's CEF UI spawns a **GPU process that crashes under FEX**
> (`cef_log.txt`: `GPU process exited unexpectedly: exit_code=8704`), taking the UI down → Steam
> relaunches it forever. Steam's `-cef-disable-gpu` launch flag does **not** propagate to the
> helper, and the in-app setting is unreachable because the UI won't stay open. This is a known
> FEX/Steam-CEF interaction (see [FEX #3900](https://github.com/FEX-Emu/FEX/issues/3900),
> [Valve #9780](https://github.com/ValveSoftware/steam-for-linux/issues/9780)).
>
> ### ⚠️ Still required on GB10 — upstream fixes do NOT cover this rig (re-tested 2026-09-05)
>
> **Correction.** An earlier revision of this section claimed the workaround was probably obsolete,
> on the strength of upstream changelogs. **That was wrong, and testing disproved it the same day.**
> Recorded here rather than deleted, because the *shape* of the failure changed and that is the
> useful part.
>
> What upstream genuinely fixed: the **Steam Client Update of 21 July 2026** states it *"fixes a
> steamwebhelper crash that occurred when hardware acceleration is enabled on NVIDIA GPUs"*
> ([Valve #9780](https://github.com/ValveSoftware/steam-for-linux/issues/9780)), and the FEX-side
> contributor — a CEF file-descriptor change FEX mishandled — was fixed in **FEX-2603** (Mar 2026).
> This rig now runs the post-fix client (`1788400362`) and FEX 2607, so both are in place.
>
> **The re-test, and what it showed.** With `hardware_acceleration_mode.enabled = true`, Steam
> relaunched and ran clean for ~4½ minutes. Pages that had already been rendered were *noticeably
> faster*. Then clicking a **library title that had never been painted before** hung on a spinner
> that never cleared, and the UI died:
>
> ```
> 17:15:00  CONSOLE(2) "Uncaught TypeError: Cannot read properties of
>           undefined (reading 'length')"   source: libraries~00299a408.js
> 17:15:32  Failed writing minidump, nothing to upload.
> ```
>
> `libraries~*.js` is the Library page code. The renderer died on **first paint of uncached
> content**; breakpad could not write the dump (the same 0-byte-dump symptom seen in June).
>
> **This is a different crash from the June one, and that distinction matters:**
>
> | | June 2026 (original) | September 2026 (post-fix) |
> |---|---|---|
> | Signature | `GPU process exited unexpectedly: exit_code=8704` | renderer death, JS TypeError, failed minidump |
> | Fires | continuously → crash-loop | only on first paint of **uncached** content |
> | Count on this rig | 5 (all 18 Jun) | 1 (5 Sep) — `8704` count **stayed at 5** |
>
> So Valve's July fix probably *did* fix the GPU-process crash it targeted. What remains is a
> **second, distinct failure that only appears under FEX** — and Valve's fix was validated on native
> x86-64 NVIDIA Linux, not on an x86-64 CEF translated onto ARM64.
>
> **Practical guidance: leave hardware acceleration OFF.** The speed-up on cached pages is real but
> costs you a UI that dies the first time you open anything new. If you want to re-test after a
> future Steam or FEX update, the tell is **not** `exit_code=8704` — grep for
> `Failed writing minidump` in `logs/console-linux.txt` and watch for a hang on a never-before-opened
> library page. Do it on an idle box, and keep a `Local State` backup.
>
> One trap when reverting: if you `kill -9` Steam, `~/.steam/steam.pid` is left pointing at a dead
> process and the **next launch silently does nothing**. `rm ~/.steam/steam.pid` first.
>
> **The fix — disable GPU acceleration at the Chromium level** (kill Steam first):
> ```bash
> pkill -9 -f ubuntu12; pkill -9 -f steamwebhelper        # stop the loop
> python3 - <<'PY'
> import json, os, shutil
> p = os.path.expanduser("~/.local/share/Steam/config/htmlcache/Local State")
> shutil.copy(p, p + ".bak")
> d = json.load(open(p))
> d.setdefault("hardware_acceleration_mode", {})["enabled"] = False
> d["hardware_acceleration_mode_previous"] = False
> json.dump(d, open(p, "w"), separators=(",", ":"))
> PY
> ```
> Then relaunch `FEXBash steam` — the UI loads and stays up. The Steam storefront/library then
> renders in software (fine; it's just the UI). **Games are unaffected** — they render through
> Proton/DXVK/VKD3D on the real GPU regardless of this setting.
>
> #### The fix has a standing performance cost
>
> Budget for it (measured 2026-09-05). With
> hardware accel off, the whole Steam UI is composited on the **CPU**, *and* that CPU work is itself
> running x86-64-under-FEX. Two consequences that look like "Steam is broken" but aren't:
>
> - **Page loads are CPU-bound**, so UI responsiveness is hostage to whatever else the box is doing.
>   Observed here: store/library pages taking **~30 s to settle** while the machine was at load
>   average ~5 (an unrelated `llama-server` at ~38% plus a stray Proton prefix at ~55%). The same
>   pages settle quickly on an idle box. Before blaming Steam, check `uptime` and
>   `ps -eo pcpu,comm --sort=-pcpu | head`.
> - **After a Steam client update the CEF caches are wiped**, so the first load of each page rebuilds
>   them and is much slower than steady state. This resolves itself.
>
> This is a genuine trade-off, not a bug: a slow-but-alive UI beats the crash-loop. Games are
> unaffected either way — once a game is running, UI sluggishness doesn't touch it.
>
> Contributing mitigations applied first (recommended, but the Local State change is the decisive
> one): disable FEX logging (`~/.fex-emu/Config.json` → `"OutputLog":""`, the FEX-dev mitigation
> for a separate CEF FD-handling crash); remove conflicting `libz/libfreetype/libfontconfig/libdbus-1`
> from `~/.local/share/Steam/ubuntu12_32/steam-runtime` so the helper uses RootFS libs (FEX wiki);
> and wipe `~/.cache/nvidia/GLCache`. Opting into Steam Client Beta did **not** help.

### Step 3: Build Box64 from Source (Cortex-X925 optimized)

```bash
cd ~
git clone https://github.com/ptitSeb/box64.git
cd box64
mkdir build && cd build
cmake .. \
  -DARM_DYNAREC=ON \
  -DCMAKE_BUILD_TYPE=RelWithDebInfo \
  -DBOX32=ON \
  -DBOX32_BINFMT=ON \
  -DCMAKE_C_FLAGS="-march=armv9.2-a+crc+sve2-aes+sve2-bitperm+sve2-sha3+sve2-sm4+memtag+profile"
make -j$(nproc)
sudo make install
sudo systemctl daemon-reload
sudo systemctl restart systemd-binfmt
```

Installs to `/usr/local/bin/box64` with binfmt handlers for x86_64 and i386 ELFs.

> **New in v0.4.4:** `make install` also drops a `box64-configurator` GUI (plus a `.desktop` entry)
> for managing per-application `RCFILE` profiles, and v0.4.4 enables **DynaCache** by default —
> Box64 now caches translated blocks across runs, so second launches start faster. Upgrading in
> place is just `git pull && cd build && cmake .. -DARM_DYNAREC=ON -DCMAKE_BUILD_TYPE=RelWithDebInfo
> && make -j$(nproc) && sudo make install && sudo systemctl restart systemd-binfmt`.

**Verify:**
```bash
box64 --version
# Box64 arm64 v0.4.4 ... with Dynarec
```

### Step 4: Configure Steam for Gaming

1. Use an **x86-64 Proton** — **11.0** (AppID `4628710`) or **10.0-4b** (`3658110`) — *not* the ARM64
   build, which cannot run here at all. Proton 10.0-4b is what NVIDIA's own Spark guide specifies and
   what most results in this log were recorded on; it is also the measured winner on
   [Half-Life 2](PROTON.md#proton-11-regression-on-half-life-2-2026-09-05). **Always record which you used.**
   See [Which Proton on ARM64](PROTON.md#which-proton-on-arm64).
2. Enable **DLSS 4 + Multi-Frame Generation** in supported games. DLSS 5 is not reachable on GB10 —
   see [DLSS 5 Status](DLSS5.md#dlss-5-status-2026-09-05-corrected-same-day).
3. Target **5120x1440 @ 120 Hz** — the ceiling is NVIDIA Linux's lack of **DSC**, not the connector, so it applies on both HDMI 2.1a and DP 1.4a. Drop to 3840×1080 if you want 240 Hz. See [Display Notes](COMPATIBILITY.md#display-notes).

**Installing a Proton build without touching the Compatibility dropdown** (that dropdown is the CEF
widget that trips the `steamwebhelper` crash). With Steam *running and fully loaded* — the URL is
silently dropped if the UI is still on "Loading user data…", which costs several confusing retries:
```bash
steam steam://install/4628710   # Proton 11.0  (x86-64 — keeps DLSS)
steam steam://install/4628740   # Proton 11.0 (ARM64) — native, no DLSS
steam steam://install/3658110   # Proton 10.0-4 — known-good baseline
```
Each one raises a single **Install** confirmation dialog you click through — it is not the crashy
widget. **But this is not a cheap call**: on this stack `steam <url>` re-runs the *entire*
`steam.sh` bootstrap under FEX before forwarding the URL to the running client — ~60 s each, with
zenity "Updating Steam runtime…" dialogs flashing over your session. Firing several in a row looks
exactly like Steam repeatedly crashing and restarting when it is doing nothing of the sort. Send
them one at a time and expect the noise. Confirm with
`ls ~/.local/share/Steam/steamapps/appmanifest_*.acf` and watch
`~/.steam/steam/logs/content_log.txt` for `update finished`.

> **⚠️ Installing a Proton does *not* pull its runtime.** Every Proton declares a
> `require_tool_appid` in its `toolmanifest.vdf`, and a `steam://install` of the Proton alone leaves
> that dependency missing — the game then fails with no useful message. Check and install it too:
> ```bash
> grep require_tool_appid ~/.local/share/Steam/steamapps/common/"Proton 11.0"/toolmanifest.vdf
> ```
>
> | Proton | Requires runtime | AppID | Installed as |
> |--------|------------------|-------|--------------|
> | Proton 10.0-4b | Steam Linux Runtime **3.0 (sniper)** | `1628350` | `SteamLinuxRuntime_sniper` |
> | Proton 11.0 x86-64 | Steam Linux Runtime **4.0** | `4183110` | `SteamLinuxRuntime_4` |
> | Proton Experimental | Steam Linux Runtime **4.0** | `4183110` | `SteamLinuxRuntime_4` |
> | **Proton 11.0 (ARM64)** | Steam Linux Runtime **4.0 - Arm64** | `4185400` | `SteamLinuxRuntime_4-arm64` |
>
> The ARM64 Proton wants a **different, ARM64-specific runtime** — easy to miss, and nothing in the
> Steam UI says so.
>
> **Don't try to run `proton run <game>.exe` directly from a shell** to skip Steam. Proton expects to
> be inside its pressure-vessel runtime container; run bare it prints
> `fsync: up and running` and exits 1 with no log, even with `PROTON_LOG=1`. Launch through Steam.
>
> Harmless noise on first prefix creation:
> `Error while copying to ".../system32/amdxcffx64.dll": No such file or directory` — that copy is
> `optional=True` in the `proton` script and the file is absent from every non-Experimental build.

To set the global default without any GUI at all, close Steam and edit
`~/.local/share/Steam/config/config.vdf` → `CompatToolMapping "0" → "name"`.
