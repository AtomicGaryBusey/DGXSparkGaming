# DGX Spark: the DLSS 5 investigation

> Part of the DGX Spark deep dive. Moved verbatim from the top-level `README.md` on
> 2026-12-01, when the README became a two-platform overview. Nothing below was reworded
> in the move; dates in it are the dates things were found.

### DLSS 5 Status (2026-09-05, corrected same day)

> **⚠️ CORRECTION.** An earlier revision of this section listed four blockers. **One (B2) was
> factually wrong** — a mistake in how this log queried NVIDIA's own package repo — one was aimed at
> the wrong software layer, and one needed rewording. The overall verdict survives, but for
> different reasons than first given. The wrong version is kept visible below because the *reason*
> it was wrong is the most useful thing here.

**Verdict: no supported path, and NR still does not reach the image.** The *host* problem is solved
— a self-built OptiScaler runs on GB10 under FEX for a full session and the ReShade deadlock is gone
— but the neural pass dispatches only twice and its resource scan rejects every candidate, with no
visible change. See [the correction](#optiscaler-runs-on-gb10--but-nr-does-not-apply-per-frame-2026-09-07),
including the claim this log got wrong first. "Impossible" was always the wrong word; "it runs" was
premature.

> **⚠️ 2026-12-01: "dispatches only twice" misreads the counter.** In the fork's source
> (`shaders/dlssnr/DlssNr_Dx12.cpp`, build 6cdb5f7), `DLSS-NR running after SR` is logged once per
> **feature creation**, and `DLSS-NR guides` only when the guide shapes change. Neither counts
> evaluations, and the fork logs no per-frame NR line at all. So the log neither shows nor rules
> out per-frame evaluation. The null result rests on the screen: no control and no `DebugView` mode
> changed the image. See [what a real integration feeds NR](#what-an-official-integration-feeds-nr-rtx-spark-war-thunder-2026-12-01).

> **⚠️ 2026-12-02: the cause of the September null result is found. NR was created and never
> evaluated.** Under Wine/Proton the fork's frame counter never advances (its Present wrapper
> returns early on the DXVK path, before the increment). NR waits for that counter to move past the
> frame its feature was created in, so it waits forever, silently. In the 24-minute session log:
> 35,902 Present calls, all at frame counter 0; 10 NR feature creations, all at "build epoch 0";
> zero "primary feature ready" lines. The fork's author fixed the same thing on 2026-11-28.
> **This is a Linux-only defect in the mod, not a limit of GB10, the driver or FEX.** The claims
> below that the pass was inert because of the exposure scan are wrong. A patched build exists and
> has **not** been run in a game yet, so "NR works on the DGX Spark" is still unproven.
> Evidence: [`evidence/2026-12-02-dgx-nr-frame-counter/`](../../evidence/2026-12-02-dgx-nr-frame-counter/).

#### What an official integration feeds NR (RTX Spark, War Thunder, 2026-12-01)

The RTX Spark session logged War Thunder's own DLSS 5 NR integration with NVIDIA's NGX logging
switch, with nothing injected. Evidence:
[`evidence/2026-12-01-warthunder-dlssnr-ngx-log/`](../../evidence/2026-12-01-warthunder-dlssnr-ngx-log/).
I checked the log here: 663 `EvaluateFeature` calls, 0 "Unsupported GPU architecture" lines.

| | War Thunder, official (RTX Spark) | OptiScaler fork, post-SR (DGX Spark, Cyberpunk) |
|---|---|---|
| NR runtime | `nvngx_dlssnr` 310.9.16, win-arm64ec | 310.8 snippet, x86-64 under FEX |
| GPU gate | passes on N1X (`m_gpuArch = 0x1b0`, compute capability 12.1, same as GB10) | not recorded |
| Pixels | change: mean abs diff 14.9/12.9/11.3 on a parked view, clean on the static tank | no change from any control, including `DebugView` |
| Evaluations | one per frame (663 in 30 s at about 19 fps) | not logged by the fork |
| Network size | output, 3270x2180 | output, 5120x1440 |
| Colour | 3270x2180 (output size) | 5120x1440 (output size) |
| Motion vectors | **3270x2180, scale 3270x2180 (output size)** | **3011x847, scale 3011x847 (render size)** |
| Exposure | **none passed** | scanned for, every candidate rejected |
| `ScalingRatio` | not logged by this runtime | unset |
| Cost | **about 27 ms per frame** at 3270x2180 (overlay: DLAA about 40 fps, DLAA + NR about 19 fps; rounded readings, not a frame-time capture) | never ran |

The cost row bears on the "Playable frame rate" estimate above. NR's network runs on the GPU, not
through the CPU translator. A GB10-family GPU has now been measured spending about 27 ms per frame
on it at 7.1 million pixels. 5120x1440 is 7.4 million, so for the DGX, NR alone would leave well
under 30 fps. That is an expectation for the DGX, not a measurement on it.

**Before or after SR is still open.** The game's `config.blk` reads `antialiasing_mode "dlss"`,
`antialiasing_upscaling "native"`, so this was most likely DLSS-SR at native resolution (DLAA).
Render size equals output size there, so output-size colour fits both "NR after SR" and "NR with SR
at 1x". The game rewrote `config.blk` in the same second NR was switched off, so these values were
read after the toggle. The game's menu says NR needs DLSS on, and the log agrees: with NR on and
DLSS off, no feature was created. That fits NR after SR, but a game's menu rule does not prove
the runtime's order. No DLSS-SR NGX log was written. The test that would settle it is a second
capture with a real upscale mode (for example `quality`). If NR's network stays at output size while
SR's input drops, NR runs after SR. That run is optional, and AGB would have to do it.

**The 310.9.16 runtime, compared here 2026-12-02.** AGB had both of War Thunder's
`nvngx_dlssnr.dll` builds copied from his laptop to this machine (he owns the game; the files stay
outside this repository, which records hashes only). Against the 310.8 copy used in September:

| | 310.8 x64 (NBA 2K27) | 310.9.16 x64 (War Thunder) | 310.9.16 ARM64EC |
|---|---|---|---|
| SHA-256 | `e16bcf15…` | `2bc19bc0…789f` | `68bb3427…a685` |
| Size | 165,840,496 | 266,424,944 | 266,489,456 |
| Exports | 55 | the same 55 names | the same 55 names |
| `DLSSNR.*` parameter keys | 61 | 62: adds `DLSSNR.MaskBlendMode` | the same 62 |

So the forwarder's export contract holds for 310.9.16, and every key it sets still exists. That is
a static comparison: 310.9.16 has not been loaded on the DGX. The ARM64EC build cannot run here
(FEX executes x86-64 only); it is for comparison.

**War Thunder's native Linux build has no NR (checked 2026-12-02).** Its Linux depot ships DLSS
Super Resolution and Ray Reconstruction as x86-64 `.so` files (310.5.3) and no NR library. The game
binary carries the engine's NR code names but has nothing to load. Evidence:
[`evidence/2026-12-02-warthunder-linux-depot/`](../../evidence/2026-12-02-warthunder-linux-depot/).

What this settles:
- **The GPU is not the blocker.** A compute-capability-12.1 part passes NR's architecture gate and
  changes pixels. GB10 reports the same 12.1, and both 310.9.16 builds carry kernels for `sm_120`
  only. That retires the architecture doubt for GB10.
- **Exposure is not required.** The official integration passes none, so the rejected exposure scan
  is not why the DGX run did nothing. In the fork, exposure feeds only its white-point estimate.

What it points at, untested:
- **Motion-vector size.** The official integration hands NR motion vectors at output size. The fork
  passes render-size guides (3011x847) for a 5120x1440 frame. That is a real difference, but on its
  own it would explain a wrong image, not an unchanged one.
- ~~**The host's output path.**~~ Answered 2026-12-02: `DebugView` did nothing because the whole pass
  returned early every frame. See the frame-counter callout above.
Refined 2026-09-05 after a 102-agent adversarial research run ([notes/](../../notes/)) plus first-hand
probes on this machine. Three-part answer:

- **Officially: no.** NVIDIA scopes DLSS 5 to GeForce RTX 50. Not just marketing —
  [NVIDIA Research's own DLSS 5 page](https://research.nvidia.com/labs/adlr/DLSS5/) (2026-09-01)
  says it *"runs locally as a rendering stage within existing game pipelines on **GeForce RTX 50
  Series GPUs**."* No Linux driver on any architecture ships the NR feature module.
- **Unofficially: a working Linux path now exists — untested on ARM64.** DLSS 5 NR was made to run
  under Linux/Proton for the first time on **2026-09-04**, on driver **610.57.04** — a branch this
  machine can install today. It bypasses the driver's NGX dispatch entirely.
  **GB10 clears every hardware gate that was measured.** See
  [the surviving path](#the-one-surviving-path--and-why-it-is-still-a-long-shot).
- **Practically: don't expect to play anything.** Realistic best case is *"feature 18 returns
  Success and composites a correct frame on a GB10"* — a genuine first worth logging, not a
  playable setting.

| | P |
|---|---|
| Feature 18 returns `Success` + correct frame on GB10 | **~35-45%** — revised up 2026-09-06: all three FEX-specific risks tested and **passed** ([C](#c--inline-hooking-under-fex--run-2026-09-05-it-works), [D](#d--ngx-forwarder-under-fex--run-2026-09-05-it-loads-and-executes), [E](#e--reshade-under-fex--run-2026-09-06-full-injection-chain-works)). Remaining risk is concentrated in one untested step: a 165 MB CUDA-bearing PE driving `nvcuda.dll` through FEX → vkd3d-proton → NVX |
| Playable frame rate | **~0%** — the effect costs 39% frame time on a 4090; GB10 has 273 GB/s against a 5090's ~1.8 TB/s, plus FEX overhead, and no MFG to spend the headroom on |

#### B1 — No R615/R616 Linux driver exists → **STANDS**

```
GET .../Linux-aarch64/610.57.04/NVIDIA-Linux-aarch64-610.57.04.run  → 200
GET .../Linux-x86_64/616.64/NVIDIA-Linux-x86_64-616.64.run          → 404
GET .../Linux-aarch64/616.64/NVIDIA-Linux-aarch64-616.64.run        → 404
```

[NVIDIA's Unix driver page](https://www.nvidia.com/en-us/drivers/unix/) lists **byte-identical**
version sets for x86_64 and aarch64: Production 595.99.02, New Feature 610.57.04, Beta 595.45.04.
DLSS 5 shipped on Windows Game Ready **616.64**. There is no R615/R616 Unix driver on *any*
architecture.

> **Framing correction:** the earlier text implied aarch64 lags x86_64. **It does not — parity is
> exact.** Linux as a whole is two branches behind Windows. This is not an ARM problem.

#### B2 — "GB10 is pinned to the 580 branch" → **DEAD. This was our error.**

NVIDIA's `sbsa` repo — GB10's own channel — carries **590, 595 and 610 up to 610.57.04**, the newest
Unix driver in existence:

```bash
$ apt-cache madison nvidia-open | grep sbsa
nvidia-open | 610.57.04-1ubuntu1 | .../compute/cuda/repos/ubuntu2404/sbsa
nvidia-open | 595.91.07-1ubuntu1 | .../compute/cuda/repos/ubuntu2404/sbsa
nvidia-open | 590.48.01-0ubuntu1 | .../compute/cuda/repos/ubuntu2404/sbsa
```

**Why we got it wrong — worth internalising.** From **R590 onward NVIDIA dropped the
branch-suffixed `nvidia-driver-<N>-open` metapackage** in that repo in favour of an unsuffixed
**`nvidia-open`** carrying the full version. Querying `apt-cache madison nvidia-driver-610-open`
returns nothing from sbsa, which reads exactly like "sbsa tops out at 580." It doesn't. **A negative
result from a package query is only as good as the package name you guessed.** Always cross-check
with `apt-cache search`, or list the repo.

The "pin" is also a local artifact: `/etc/apt/preferences.d/` de-prioritises only `*580*` packages
from the CUDA repo (steering those to Canonical's packaging). **Nothing pins 590/595/610.** NVIDIA's
[DGX Spark release notes](https://docs.nvidia.com/dgx/dgx-spark/release-notes.html) contain no pin,
hold, or do-not-upgrade language — they document 580.159.03 as a shipped baseline, and this rig
already runs *newer* (580.173.02).

*One sub-claim survives:* an NVIDIA staff post (2026-03-12) warned *"driver 590 and hwe kernels are
not yet supported on the Spark"*, and one user hit a frozen desktop on 590 — recovered by `apt`
downgrade over SSH, **not a reflash**. So "bricked" overstated it. That was a March caveat about
R590; it is not evidence about 610 in September.

**A clean 610 upgrade path exists on this rig right now** (verified by simulation, no DKMS,
Secure Boot stays on) — prebuilt open modules match the running kernel exactly:

```bash
$ apt-cache policy linux-modules-nvidia-610-open-nvidia-hwe-24.04
  Candidate: 6.17.0-1032.32        # == the running kernel
$ sudo apt install nvidia-driver-610-open linux-modules-nvidia-610-open-nvidia-hwe-24.04
```

**This does not deliver DLSS 5** (610 < 616), and it brings **no new NGX capability at all**.
Diffing the two drivers' *Listing of Installed Components* chapters, 610.57.04 ships an
NGX component set identical to 580.173.02 — same `_nvngx.dll`, `nvngx.dll`, `nvidia-ngx-updater`,
only the `libnvidia-ngx.so.<ver>` number differs. **No neural-rendering component appears in
either.** Upgrade for [Vulkan/gaming performance](#experiments-worth-running)
if at all — never expecting it to move DLSS.

#### B3 — "DLSS 5 is scoped to GeForce RTX 50" → **STANDS, but the reasoning was wrong**

The earlier text argued from *silicon capability* — that GB10 is the wrong hardware tier. **That is
not defensible.** NVIDIA's own [RTX Spark page](https://www.nvidia.com/en-us/products/rtx-spark/)
lists **`NVIDIA DLSS: DLSS 5`** for a 20-core Grace + 6144-core Blackwell superchip — GB10's
configuration. Grace-Blackwell silicon is *not* architecturally excluded.

What actually holds: NVIDIA's [DLSS technology page](https://www.nvidia.com/en-us/geforce/technologies/dlss/)
publishes an RTX 50/40/30/20 matrix in which *3D-Guided Neural Rendering* is checked for **RTX 50
only**. Correct wording:

> DLSS 5 is enabled by NVIDIA only on GeForce RTX 50 Series and on the Windows-only RTX Spark
> platform. **GB10 on Linux is excluded by driver branch and product segmentation — not by silicon.**

#### B4 — "dxvk-nvapi lacks Streamline 2.14" → **WRONG LAYER. Replaced by B4′.**

Three corrections: Streamline's newest public release is **v2.12.0** (2026-06-23) — **there is no
public 2.13 or 2.14**, and this log repeated the "2.14" requirement without a primary source, which
was sloppy. Streamline is also Windows-x86_64-only *by construction*. And dxvk-nvapi never
implements DLSS anyway — its own README: *"DXVK-NVAPI does not implement DLSS, Reflex or PhysX. It
mostly forwards the relevant calls."* No project in the DLSS 5 ecosystem uses Streamline or NVAPI;
they call raw NGX `NVSDK_NGX_Feature_Reserved18`. **B4 was never load-bearing.**

> **B4′ — No Linux driver at any version ships the neural-rendering snippet, and NGX version-gates
> snippets.** Verified on this rig:
> ```bash
> $ strings /usr/lib/aarch64-linux-gnu/libnvidia-ngx.so.580.173.02 | grep -ci dlssnr
> 0                                    # no NR snippet; dlssg (frame gen) IS present
> $ strings … | grep -iE 'requires newer|Snippet Validation'
> NGX Core|Validation|Error: Snippet requires newer driver %s > %s|
> NGX Core|Validation|Error: Snippet requires newer GPU %X > %X|
> NGX Core|Snippet Validation|API %d.%d|GPU %s|Min Driver %s|Version %d.%d.%d|
> ```
> The driver ships exactly three Windows-PE bridges — `_nvngx.dll`, `nvngx.dll`, `nvngx_dlssg.dll`
> — and **no `nvngx_dlssnr.dll`**. NGX Core is built from `r580/r582_69` and gates snippets on
> *both* minimum driver version *and* GPU architecture. **That is the real wall.**

#### The four gates that actually matter

| # | Gate | State | Evidence |
|---|------|-------|----------|
| 1 | An R615/616+ Linux/aarch64 driver must exist | ❌ | 616.64 URLs 404 on both arches |
| 2 | That driver must ship an NR snippet for Linux | ❌ | `grep -c dlssnr` → 0 in driver *and* public SDK |
| 2b | …and in **aarch64**, for native ARM apps | ❌ | SDK ships only `Linux_x86_64` / `Windows_x86_64` |
| 3 | NVIDIA must not SKU-gate GB10 out | ⚠️ **not an arch gate** | probe: `GPU architecture : 0x7FFFFFF` (wildcard) — no arch check can fire. Segmentation is in NVIDIA's product matrix, not the NGX arch check. A deny list exists but is absent here |
| 4 | A Vulkan NR path must survive DXVK → FEX | ❌ | NR ecosystem is **D3D12-only**; winevulkan cannot host PE Vulkan layers |

**The probe moved gate 3 from "hard silicon wall" to "policy + packaging".** That is a meaningfully
better position than the first analysis claimed — the hardware is willing; NVIDIA simply ships
nothing that would run on it.

**Only B2 fell — and B2 was never one of these gates.** It was a factual error about a package repo.

| Horizon | P(DLSS 5 running in a game on this GB10) |
|---------|------------------------------------------|
| 3 months | **~2%** |
| 12 months | **~15%** |
| Ever | **~35%** |

#### The one surviving path — and why it is still a long shot

Of **24 candidate routes put through a 3-lens adversarial refutation, exactly one survived.**

**Community NGX feature-18 forwarder under Proton x86-64 + FEX.** DLSS 5's NR model ships as a
game-side snippet (`nvngx_dlssnr.dll`, build 310.8.x, ~165 MB). The working implementations call
**the snippet's own exports directly**, bypassing the driver's NGX dispatch — which is why the
"580 core has no NR feature" wall does not apply. From
[NapXDD/addon-dlssnr-linux](https://github.com/NapXDD/addon-dlssnr-linux), the snippet checks that
its caller's module path contains `nvngx.dll`, so the shim is *named* `nvngx.dll_nrfwd.dll` and does
nothing but forward Init/Create/Evaluate/Release.

**Evidence it works on Linux at all — one solid report, not two:**

- **RTX 5070, driver 610.57.04, Arch, Proton 10.0** — `CreateFeature(18) => 0x1 (Success)`, ~21,600
  consecutive evaluates over eight minutes.
- ⚠️ A second "RTX 4080 success" was **misreported in our own research notes**.
  [Issue #3](https://github.com/NapXDD/addon-dlssnr-linux/issues/3) is a **failure** report against
  that forwarder (process dies in the trampoline, feature 18 never created); the success on that
  machine came from a *different* implementation. Corrected here — see
  [notes/](../../notes/2026-09-05-dlss5-research-critique.md).

**What GB10 already satisfies — all measured first-hand on this machine:**

| Gate | Result |
|---|---|
| NGX architecture | 610 core: `Blackwell detected, chip is 5b` → `GPU architecture : 0x1B0` = exactly the `Blackwell2` value the snippet demands. (580 core reports the even-more-permissive `0x7FFFFFF`.) |
| FP8 tensor path | `QMMA.16832.F32.E4M3.E4M3` sm_120 executes correctly |
| Vulkan interop | `VK_NVX_binary_import` rev 2 + `VK_NVX_image_view_handle` rev 3 — satisfies vkd3d-proton's `supports_cubin_64bit` |
| FEX thunking | FEX-2607 thunks `vkCreateCuModuleNVX`, `vkCreateCuFunctionNVX`, `vkCmdCuLaunchKernelNVX`, `vkGetImageViewHandle64NVX`, with `VkCuLaunchInfoNVX` repacking. **Not another `VK_EXT_descriptor_buffer` gap.** |
| NVAPI | Proton 11's `nvapi64.dll` exports all 12 D3D12 CUDA-interop entry points |
| Device identity | GB10 reports as `GB200`/`GB202` to NVAPI with **no spoofing needed** |

**Why it is still ~20-30%, not a plan:** Detours-style prologue hooking under FEX's JIT is untested;
so is ReShade's `dxgi` hook under FEX, and driving a 165 MB CUDA-bearing PE through
FEX → vkd3d-proton → NVX. There is also a **known instability on x86-64**:
[dxvk-nvapi #393](https://github.com/jp7677/dxvk-nvapi/issues/393) — `NvAPI_D3D12_GetCudaSurfaceObject`
never returns on 610.57.04 + vkd3d-proton 3.0.1; disabling it avoids the crash but yields a constant
black frame, proving that path is load-bearing.

> **Legal and safety line this repo will not cross.** `nvngx_dlssnr.dll` is NVIDIA proprietary,
> ships inside retail games, and is **not redistributable** — it must never become a committed
> artefact here. The only legitimate acquisition is owning a DLSS 5 title. **Do not use one-click
> installers** (`DLSS5oneclick`, `1-Click-DLSS5`, `DLSS-5-Feeder-RenoDX`): they redistribute a
> leaked unsigned DLL, there is a confirmed harm case (hash-mismatched DLL → permanent
> `0xBAD00002`), and a mismatched model *reports `Success` on every evaluate and then crashes the
> game minutes in*.

#### Path A progress — 2026-09-06

The add-on was the missing piece. **It is now built from source** on this machine, and the whole
injection scaffold is verified on GB10.

**Building `dlssnr-linux.addon64` without `sudo`** (the project's own `install-deps.sh` wants
`apt-get install` plus a remote script piped to root — declined; all of this came from official
archives, unpacked locally):

| Piece | Source | Note |
|---|---|---|
| clang **20**.1.2 | Ubuntu archive | **clang-18 fails**: MSVC's STL hard-errors `STL1000: expected Clang 19.0.0 or newer`. clang-20 is in Ubuntu's own archive — no need for the `_ALLOW_COMPILER_AND_STL_VERSION_MISMATCH` hatch |
| MSVC CRT + Windows SDK | `xwin` 0.10.0 (native aarch64) | 630 MB. **`splat` alone does nothing** — the sequence is `download` → `unpack` → `splat` |
| DXC 1.9 | Microsoft release, x86-64 only | **Runs under box64** — an x86-64 shader compiler on an ARM64 host. Compiled all 4 HLSL compute shaders to DXIL |
| Detours, ReShade, ImGui, NGX headers | `renodx` submodules | ReShade bundles the exact ImGui it demands (`deps/imgui`, `IMGUI_VERSION_NUM != 19250` is a hard error) |

Result: **242,176 bytes — byte-identical in size to the upstream release**, which corroborates that
their published binary matches its published source.

> Since **2026-09-06** the local build is **patched** and no longer matches upstream (242,688 bytes)
> — see [the NR parameter contract](#the-nr-parameter-contract--recovered-from-nvidias-own-plugin).
> `DLSSNR.UICorrection` no longer hardcodes `1` (nothing supplies a UI layer for it to correct), and
> the five optional resource inputs are cleared every frame because the parameter block is shared
> with the game's own DLSS feature, so an unwritten key holds whatever was last in it.

**Verified on GB10** (PEAK, DX12, 5120×1440, Proton Experimental):

```
Registered add-on "DLSSNR Linux" v0.0.0.0 using ReShade API version 18
[DLSSNR Linux] DLSSNR Linux loaded (clang x86_64-pc-windows-msvc, built on Linux)
[DLSSNR Linux] environment: Wine/Proton 11.0
[DLSSNR Linux] swapchain created: 5120x1440 format=28 [srgb (SDR)] buffers=3
```

It loads, registers, detects Proton, and hooks the swapchain — then stops, because **PEAK has no
DLSS**. Per the add-on's README: *"this add-on runs off the game's DLSS-SR output, so DLSS must be
active."* NR is not synthesised from nothing; it post-processes a DLSS-SR frame. Any test title
**must** have working DLSS Super Resolution.

**Also settled: CDPR has not shipped DLSS 5.** Cyberpunk 2077 ships `nvngx_dlss.dll`,
`nvngx_dlssg.dll` and `nvngx_dlssd.dll` but **no `nvngx_dlssnr.dll`** — so the circulating CP2077
neural-rendering footage is this same injection route, not native support (confirmed by AGB).
**NBA 2K27 remains the only legitimate source of the model.**

#### The last untested step — and what the harness proved

A hand-written D3D12 harness (`tools/fex-tests/`) took the chain as far as it can go without the
add-on. On GB10 under FEX:

```
adapter: NVIDIA GB10  vendor=0x10DE device=0x2E12
NVSDK_NGX_D3D12_Init_Ext => 0x1   GetCapabilityParameters => 0x1
nrfwd_init  => 1        ← the 158 MB CUDA-bearing NR snippet LOADS AND INITIALISES
CreateFeature(18) => 0x1
EvaluateFeature   => 0xBAD00005 (InvalidParameter)
GPU execute => completed;  device removed reason => 0x0 (healthy)
```

**`nrfwd_init => 1` is the real result** — Path A's last untested step (a 158 MB CUDA-bearing PE
driving `nvcuda.dll` through FEX → vkd3d-proton → NVX) works on GB10.

> ⚠️ **`CreateFeature` proves nothing on its own — verify with a bogus feature id.** A control
> forwarder built identically but requesting **feature 99** also returned `0x1 Success` with a live
> handle, and `EvaluateFeature` returned the same `0xBAD00005`. The snippet does not validate the
> feature number at these entry points. An earlier draft of this section was about to claim
> "DLSS 5 Neural Rendering created on GB10 — a world first"; the control killed it. Hand-supplying
> the ~61 DLSSNR.* parameters could not close the gap either, which is precisely why the real
> add-on — which encodes the correct protocol — was needed.

#### Path A executed — 2026-09-06 (Cyberpunk 2077 on GB10)

**Feature 18 was created *and evaluated* on a GB10, driven by a real game's DLSS-SR output.** This
is the furthest this log has taken the chain. It is *not* yet a claim that the resulting frame is
correct — the caveats below are the important part.

Setup: Cyberpunk 2077, **Proton Experimental**, 5120x1440, ReShade 6.8.0.2155 as `dxgi.dll`,
`dlssnr-linux.addon64`, the `nvngx.dll_nrfwd.dll` forwarder, and `nvngx_dlssnr.dll` symlinked out of
NBA 2K27. Launch options:
`PROTON_ENABLE_NVAPI=1 WINEDLLOVERRIDES="dxgi=n,b" %command% -skipStartScreen`

```
ngx-probe: hooked 5 NGX exports on _nvngx.dll
swapchain created: 5120x1440 format=28 [srgb (SDR)] buffers=3
ngx-probe: D3D12_CreateFeature(feature=1 [SuperSampling (DLSS-SR)])
             Width=2970 Height=835   OutWidth=5120 OutHeight=1440
ngx-probe: D3D12_EvaluateFeature #1
             Color 2970x835 f10 - Output 5120x1440 f10 - Depth 2970x835 f39
             MotionVectors 2970x835 f10 - Jitter -0.245/0.430 - MV.Scale 2970/835
nr-fwd: forwarder loaded
nr-fwd: float parameters go through vtable slot 6
nr-fwd: snippet init => 0x1 (Success)
nr-fwd: model nvngx_dlssnr.dll -- version 310.8.0.0, 165840496 bytes, sha256=e16bcf15...
nr-fwd: CreateFeature(18) => 0x1 (Success) handle=0000000075D6F070
nr-fwd: textures 5120x1440 format=10 (answer, original, proxy)
nr-fwd: EvaluateFeature #1 => 0x1 (Success)
nr-fwd: EvaluateFeature #2 => 0x1 (Success)
nr-fwd: EvaluateFeature #3 => 0x1 (Success)
```

**Why this got further than the hand-written harness.** The harness stalled at
`EvaluateFeature => 0xBAD00005 (InvalidParameter)`. The add-on succeeds because it **probes the
`NVSDK_NGX_Parameter` vtable at runtime** instead of assuming a layout — `float parameters go
through vtable slot 6`, not the slot 1 the harness assumed. That one line explains every
`0xBAD00005` in the previous experiment. Guessing an ABI failed; measuring it worked.

**What this does NOT prove — read before citing it:**

1. **No control was run.** The feature-99 experiment proved `CreateFeature` rubber-stamps. There is
   **no equivalent control for `EvaluateFeature` yet.** Until a deliberately bogus input is shown to
   be *rejected*, `Success` is suggestive, not conclusive.
2. **No visual confirmation.** F10 was toggled three times (`pass DISABLED` / `ENABLED` /
   `DISABLED`) with no change observed. Given what NR actually is (next section), subtlety is
   expected — but "subtle" and "not running" are indistinguishable without an A/B capture.
3. **Under 600 frames rendered.** `kHeartbeatEvery = 600` and no `#600` line was ever logged, so the
   session presented fewer than 600 frames total — under 5 FPS. Nothing here measures performance.

**The session ended in a deadlock — since attributed to ReShade, NOT to the NR pass.** Loading a
save wedged the game: all 71 threads parked (62 in `anon_pipe_read`, 5 futex, 3 poll), **0% CPU
across a 20 s sample**, no log growth for 11 minutes, no `dma_fence` waits, no Xid, nothing in
`dmesg`. A four-layer bisection run the same evening (below) traced it to ReShade itself. The NR
pass was already **DISABLED** when the game died, which was the first clue that it was not the
culprit.

Raw log: `~/dgx-gaming-work/evidence/cp2077-dlssnr-2026-09-06-run1.log`.

#### The deadlock is ReShade's, not DLSS 5's — bisected 2026-09-06

Blaming the NR pass would have been the natural write-up: it was the newest, least-understood thing
in the process. It was also wrong. `tools/dlssnr-control-run.sh` arms one layer of the injection
chain at a time; the layers were run in order on **the same save, the same scene, and settings
pinned and verified from the game's own `UserSettings.json`** (DLSS Balanced, Frame Generation off —
the configuration the hang actually occurred in).

| Layer | What is in the process | Trigger scene | Result |
|---|---|---|---|
| `baseline` | nothing — stock Cyberpunk | save load | **clean**, 20/20 samples alive |
| `baseline` | nothing — stock Cyberpunk | **character call, face on screen** | **clean**, 36/36 samples alive |
| `reshade` | ReShade only — **no add-on, no NR code** | **character call, face on screen** | **DEADLOCK** |
| `probe` / `nr` | not reached — the bisection stops at the first hanging layer | | |

CPU per 15 s sample is unambiguous — a live game holds 9,000-17,000 ticks; the deadlock floor is
10-23. There is no judgement call in that.

**ReShade's presence is necessary for the hang.** The identical scene that kills the `reshade` layer
plays through untouched with ReShade absent.

**The mechanism is NOT known.** A marker appears in both hanging runs and neither clean one:

```
WARN | Ignoring LoadLibrary('PhysX3Common_x64.dll') call to avoid possible deadlock.
```

> ⚠️ **The obvious reading of that line is wrong, and this log published it before checking.**
> It looks like "ReShade refused to load PhysX, so the game waits forever for a module that never
> arrives" — tidy, plausible, and false. ReShade's source (`source/hook_manager.cpp`) says
> otherwise:
>
> ```cpp
> const HMODULE handle = trampoline(lpFileName);   // the real LoadLibrary — unconditional
> if (handle != nullptr && handle != g_module_handle)
>     install_delayed_hooks(lpFileName, true);     // only ReShade's own bookkeeping
> return handle;                                   // real handle returned regardless
> ```
>
> `install_delayed_hooks()` is what gives up on a `try_to_lock` failure, and all it skips is
> installing *ReShade's* hooks into the newly loaded module. **PhysX loads normally and the game
> gets a valid handle.** Nothing is refused. A "preload PhysX so ReShade need not refuse it"
> experiment was planned off this misreading and would have tested nothing.

What the line *does* indicate is **contention inside ReShade's hook machinery** at the moment of the
hang: `s_delayed_hook_paths_mutex` was already held by another thread, on two threads in the same
millisecond in the 20:13 run and three in the 19:12 run. That is a symptom worth keeping, not a
diagnosis. **The mechanism remains unidentified — the next step is thread backtraces from the
deadlocked process, not another blind experiment.**

> **This constrains the whole injection route regardless of mechanism.** The NR add-on *requires*
> ReShade — that is how it obtains its D3D12 hooks and overlay. Since ReShade alone reliably
> deadlocks Cyberpunk on this rig, **no DLSS 5 result can survive a normal play session here**,
> however well feature 18 behaves in isolation. It also re-explains the "<600 frames rendered" note
> above: that session was not slow because NR is expensive, it was walking into this deadlock the
> whole time.

Reports: `~/dgx-gaming-work/runs/control-*.txt`.

#### Escaping ReShade — OptiScaler built from source on ARM64 (2026-09-07)

Since ReShade is the blocker and the NR add-on *requires* ReShade, the way forward is a different
injector. **OptiScaler** proxies `dxgi`/`winmm`/`version`/`d3d12` directly and never loads ReShade.

**Upstream OptiScaler has no neural rendering.** Cloned and grepped the official tree
(`optiscaler/OptiScaler`, 632 sources): `dlssnr` → **0 files**. Its only DLSS-5 references are jokes
in the menu strings (*"Neural Slop Sampling with DLSS5"*). NR lives in community forks, and the
build in the circulating screenshot is one of them — its commit `0910b95` is **not** in the official
repo, and its "v0.8.0-dev" postdates upstream's v0.9.4.

**What "the patched files from RenoDX discord" actually are.** Not a patched model. From the fork's
own install doc: *"For **RTX 20/30/40**, obtain the compatibility runtime…"* — it is a compatibility
build for **pre-Blackwell** cards. GB10 reports `sm_120` and passes every gate we measured, and the
**retail** 310.8.0.0 model already returned Success here. We never needed that file.

**The caller check, verified against the binary.** The fork's `FORWARDER_INVESTIGATION.md` says the
model resolves its caller via `RtlPcToFileHeader` and rejects any path not containing `nvngx.dll`
with `FAIL_PlatformError`. `RtlPcToFileHeader` **is** imported by our retail copy, and a UTF-16
`nvngx.dll` string is present. So the bypass is a *naming trick* (`nvngx.dll_dlssnr.dll`), **not a
binary patch**. That document also independently states *"the float setter lives at vtable slot 6"* —
matching what our own add-on's runtime probe found, from a completely separate codebase.

**Built from source, not downloaded.** `tools/build-optiscaler-nr.sh` builds
[wilsjo2/OptiScaler-DLSSNR-PreSR-Multipass](https://github.com/wilsjo2/OptiScaler-DLSSNR-PreSR-Multipass)
(GPL-3.0) with clang-20 + xwin + lld-link — **no MSBuild, no Visual Studio, no sudo, no prebuilt
DLL from anyone.** Supply chain checked first: its OptiScaler base files are byte-identical to
upstream, and **28 of its 30 bundled `.lib` blobs match upstream byte-for-byte** (the other two are
NVIDIA's own nvapi libs from `NVIDIA/nvapi`). It bundles **no** NR model.

Result: `OptiScaler.dll` **28,972,544 bytes**, PE32+ x86-64, 947 exports, 37 `DLSSNR.*` keys, plus
the `nvngx.dll_dlssnr.dll` forwarder (25 exports). **199/199 sources compile with zero changes to
OptiScaler's own logic** — every patch is a portability fix where MSVC is lax and clang is correct:

| Fix | Why MSVC never sees it |
|---|---|
| clang's intrinsic headers must precede xwin's `crt/include` | MSVC declares `_mm_*` as extern functions its compiler implements; MSVC's `xmmintrin.h` made clang emit calls to a nonexistent `_mm_rsqrt_ss` |
| `-DUNICODE -D_UNICODE` | code passes `L"..."` to `GetModuleHandle`; MSVC projects define these by default |
| `-D_CRT_USE_BUILTIN_OFFSETOF` | the UCRT's `offsetof` uses `reinterpret_cast`, so imgui's `IM_STATIC_ASSERT(offsetof(...))` is not constant |
| `-fms-runtime-lib=dll` | bundled FidelityFX libs are `MD_DynamicRelease`; clang defaults to `MT` and lld rejects the mismatch |
| Case-sensitivity shims (symlinks, both include-path and *relative*) | `Config.h`/`config.h`, `Dxgi_Proxy.h`/`DXGI_Proxy.h`, `bcds_*`/`BCDS_*`, lowercase SDK libs. Windows does not care |
| `sl_pcl.h`: `using to_underlying = std::to_underlying;` | a type alias to a **function template** — invalid C++. MSVC reports `__cplusplus == 199711L` without `/Zc:__cplusplus` (it gates C++23 on `_MSVC_LANG`), so it never compiles that branch |
| in-class `inline static` of a nested type → out-of-line | evaluates the nested type's initialisers while the enclosing class is incomplete |
| `static` after an `extern` declaration (incl. via `VALIDATE_HOOK`) | does **not** get internal linkage, so every TU emits the symbol and lld reports duplicates |

#### OptiScaler runs on GB10 — but NR does NOT apply per frame, 2026-09-07

> ⚠️ **CORRECTION (same day).** This section first claimed "**3,983 evaluates, NR dispatching every
> frame**". That was **wrong**, and it is the most serious error in this log so far — it was written
> up, committed and pushed before being checked. `NVSDK_NGX_D3D12_EvaluateFeature` is the *generic*
> NGX evaluate hook: those 3,483 calls are **Cyberpunk's own DLSS-SR**, which OptiScaler hooks and
> logs. The NR-specific counters tell the real story:
>
> | log line | count |
> |---|---|
> | `NVSDK_NGX_D3D12_EvaluateFeature` (generic — the game's DLSS-SR) | 3,483 |
> | `Dispatch DLSS-NR running after SR` | **2** |
> | `Dispatch DLSS-NR guides` | **2** |
> | `DLSS-NR exposure scan` (every candidate **rejected**) | 124 |
>
> What surfaced it was AGB toggling **Enable Neural Rendering** in the overlay and reporting that
> the image looked **identical either way**. That is exactly consistent with a pass that is not
> running, and it beat every counter I had been reading.

**What is actually established:** OptiScaler built from source here **loads, initialises and runs**
on a GB10 under FEX, and **the ReShade deadlock is gone** — the character-call scene that wedged
ReShade twice played through untouched. The NR snippet loads, the forwarder loads, the vtable slot
is discovered, and NR dispatches **twice**. It does not run per frame, and it changes nothing on
screen.

```
OptiScaler v10.0.0-dev (6cdb5f7) (20260907_060000) loaded      <- our own build
hkD3D12CreateDevice Adapter Desc: NVIDIA GB10
DlssNr.Enabled: true
InitDLSS _CreateFeature result: NVSDK_NGX_Result_Success
DlssNr_Dx12 Neural Rendering start!
EnsureForwarder DLSS-NR forwarder loaded from ...\nvngx.dll_dlssnr.dll
DiscoverFloatSlot DLSS-NR float parameters go through vtable slot 6
Dispatch DLSS-NR guides: depth inverted, motion vector scale 3011 x 847, guides 3011x847
Dispatch DLSS-NR running after SR: target 5120x1440, model 5120x1440, guides 3011x847
NVSDK_NGX_D3D12_EvaluateFeature - Handle: 1000000
```

**The ReShade deadlock is gone.** The character-call scene that wedged ReShade twice — the
discriminating trigger from the bisection above — played through untouched. That closes the loop:
ReShade was the blocker, and changing the host removes it. The OptiScaler log records **zero**
PhysX-related events; it is not even an occurrence here. **This part stands.**

**NR does not reach the image — five independent signals, 2026-09-07.** Tested at 5120x1440
fullscreen and again at 1920x1080 windowed, ~22 min, 87 samples, clean exit:

| Signal | Result |
|---|---|
| Toggling **Enable Neural Rendering** in the overlay | no visible change |
| **Debug view** (`Proxy` / `Model output` / `Difference`) | **no visible change** — and this is supposed to *replace* the image |
| `dlssnr-capture/` folder (AutoCapture defaults **true**, writes on first run) | **never created** |
| Exposure scan | **every** candidate rejected, incl. correctly-shaped `5120x1440 fmt 10` UAVs |
| Frame Generation on vs off | no difference either way |

The second row is the decisive one. `DebugView` is documented in OptiScaler's own ini as
*"0 off, 1 the picture the model sees, 2 its raw answer, 3 what it changed amplified twenty times.
**A flat grey difference view means the model is doing nothing.**"* AGB saw **not even flat grey** —
no change at all, from any control. A debug view that cannot alter the displayed frame is not a
model doing nothing; it is a pass that is **not in the render path**. In AGB's words: *"a control
panel that literally does nothing."*

**So: the injection route delivers a working host and a fully loaded model, and stops short of the
pixels.** Given how much circulating footage implies otherwise, that is worth recording as
carefully as a success would have been.

**Both insertion points have now been tested, each with a clean single-variable config, and each
reproduced twice.** `[DlssNr] RunBeforeSR` controls where NR inserts relative to upscaling, and it
is the only knob that changes behaviour at all:

| `RunBeforeSR` | Exposure scan | NR pass | Game |
|---|---|---|---|
| `false` (default, post-SR) | **rejects every candidate** | inert — no control in the panel alters a pixel (**2026-12-02: because it was never evaluated, not because of the scan**) | runs fine |
| `true` (pre-SR) | **adopts 8 resources** | never builds its feature | **hangs**, killed by the engine watchdog |

**Neither produces working Neural Rendering on this stack.** Post-SR, ~~NR cannot find anything to
work on~~ NR is never evaluated (corrected 2026-12-02, see the callout near the top). Pre-SR, it finds resources and the game wedges before the pass ever runs.

The pre-SR hang is extremely reproducible — three crashes, byte-identical signature:

```
Message: Watchdog timeout! (120 seconds)
File: E:\R6.Release\dev\src\common\engine\src\engineWatchdog.cpp  Line: 198
stopThreadID: 520      uptimeSeconds: 142 / 144 / 143
```

Same thread, same timeout, within two seconds across three runs — and the third of those was the
clean run with **only** `Enabled`, `RunBeforeSR`, `DebugView` and `AutoCapture` set. It always stalls
at the same point in the same scan (`near-miss #28`, UAV shapes `2560x1x1` and `15360x1x1`).

*A confound that turned out not to matter:* the first two pre-SR runs were contaminated — OptiScaler
writes overlay changes back to its ini on exit, so `Style=1`, `WhitePointSource=2`, `CompareTags` and
an empty `ScanAnchors` were sitting under the values this log set, unnoticed. The clean run
reproduced the stall exactly, so those were **not** the cause. **Re-read `OptiScaler.ini` before
editing it; it is not a file you own.**

*Cost is a real lever, but not the cure:* at `WorkingScale=1.0, Passes=3` the pre-SR path produced
**19x `VK_ERROR_DEVICE_LOST`** and froze on the first logo frame. At `WorkingScale=0.5, Passes=1`
the device loss disappeared entirely and the logo rendered at 49 FPS — then stalled anyway. The GPU
is never at fault: **no Xid, no kernel error, 35 C throughout**. Vulkan-level device loss and
CPU-side stalls only (`33 futex_wait_multiple + 33 futex_do_wait + 10 poll`, GPU idle at 2%).

Evidence: `~/dgx-gaming-work/evidence/optiscaler-runbeforesr-clean-*.log`,
`watchdog-Cyberpunk2077-*.txt` (x3), `stacks-nr-runbeforesr-stall-*.txt`.

*Also unresolved:* OptiScaler rewrites its own ini with spaces (`LogToFile = true`) and then wrote
**no log at all** for the 1080p session — quite possibly its parser not accepting the format it
emits. Fix logging before the next attempt; without it, diagnosis degrades into inference from
process maps and missing folders, which is exactly how two wrong readings got published below.

**For the record, the exposure-scan rejections:**

```
NoteResource DLSS-NR scan near-miss #4: UAV dim 3 5120x1440x1 fmt 10 (filter rejected)
NoteResource DLSS-NR scan near-miss #5: UAV dim 3 5120x1440x1 fmt 27 (filter rejected)
NoteResource DLSS-NR scan near-miss #6: UAV dim 3 2560x720x1 fmt 27 (filter rejected)
```

Candidates at the right resolution and plausible formats are being filtered out. Whether that is a
Cyberpunk-specific resource-shape mismatch, an ordering problem, an OptiScaler tuning knob
(`RunBeforeSR`, `Passes`, `WorkingScale`, `ScalingDownscaler` are all still `auto`), or something
FEX-specific is **not yet known**. That is the next thing to investigate.

Independent corroboration worth noting: `DiscoverFloatSlot ... vtable slot 6` is a completely
separate codebase rediscovering exactly what our own add-on's runtime probe found.

**Performance — and note this is performance with NR effectively OFF, since the pass never ran.** 6,685 frames at 5120x1440, NR running *after* SR
(3011x847 -> 5120x1440): **mean 65.3 ms = 15.3 FPS**, min 4.8 ms, max 4784 ms. A 60-frame window
during in-world gameplay averaged **117.8 ms = 8.5 FPS**. The whole-session mean is flattered by
cheap menu frames; the gameplay window is the pessimistic end. Either way this log's earlier
"~0% playable" estimate was **too pessimistic** — this is not playable, but it is not 1 FPS either.

> **What is still NOT proven.** NR has never been shown to affect a single pixel on this machine.
> The `Enabled` toggle produces no visible change because the pass is not dispatching per frame.
> Everything below the host layer — snippet load, forwarder, feature creation, vtable discovery —
> works; the pass itself does not reach the image.

#### The bug that cost three launches: clang + dynamic MSVC CRT vs Wine's builtin

The first three attempts died at `err:module:loader_init "<name>.dll" failed to initialize` with an
access violation, and produced **three confident wrong diagnoses** before any evidence was gathered:
a `dxgi` self-import, then a proxy-name collision, then my own build patches. Renaming the proxy to
`winmm` disproved the first two — identical fault, different name.

`tools/wine-dll-loadtest.sh` answered it in seconds by reporting the *module* of the fault:

```
fault address : 0x6FFFFBFE2EB0
faulting module: C:\windows\system32\MSVCP140.dll   <- BELOW our DLL's base: never our code
RVA            : 0x12EB0
```

A 30-line control DLL then isolated it completely:

| Minimal DLL, identical toolchain | Wine builtin CRT | Genuine Microsoft CRT |
|---|---|---|
| `-fms-runtime-lib=dll` (dynamic) | **crash, ERROR_NOACCESS (998)** | **loads** |
| `-fms-runtime-lib=static` | **loads** | — |

**Clang-built DLLs linking the dynamic MSVC CRT fault inside Wine's builtin `MSVCP140.dll` under
FEX.** And the reason it was so well hidden: the prefix *already* had `"msvcp140"="native,builtin"`,
but with **no native file present Wine silently falls back to its builtin**. The override only bites
once the real DLLs exist.

**Fix:** drop Microsoft's genuine CRT beside the game exe. Obtained officially — the package URL
came out of the **VS manifest xwin had already cached**
(`Microsoft.VC.14.44.17.14.CRT.Redist.X64.base.vsix`), verified against the SHA-256 in Microsoft's
own manifest before unpacking. No installer, no third-party mirror.

*Dead end for the record:* the static-CRT route compiles 199/199 but fails to link — four undefined
`__imp_` C++ locale symbols, because the bundled FidelityFX libs are `/MD` and dllimport-declared
std symbols have no static counterpart. Stripping their `.drectve` directives gets close but not
past those four.

#### The working configuration (Cyberpunk 2077, 2026-09-07)

| File | What |
|---|---|
| `bin/x64/winmm.dll` | OptiScaler, built by `tools/build-optiscaler-nr.sh`. **Not `dxgi`/`version`/`d3d12`/`winhttp`** — the build imports those, and a proxy cannot statically import what it impersonates |
| `bin/x64/nvngx.dll_dlssnr.dll` | NR forwarder (satisfies the snippet's `RtlPcToFileHeader` caller check) |
| `bin/x64/nvngx_dlssnr.dll` | **your own retail** 310.8.0.0 model, symlinked from NBA 2K27 |
| `bin/x64/msvcp140*.dll`, `vcruntime140*.dll`, `concrt140.dll` | genuine Microsoft CRT — **required**, see above |
| `bin/x64/OptiScaler.ini` | `[DlssNr] Enabled=true` |
| prefix `user.reg` | `"winmm"="native,builtin"` (+ the CRT names) in `[Software\Wine\DllOverrides]` |
| `REDprelauncher.exe` | replaced by a 10 KB shim that launches `bin\x64\Cyberpunk2077.exe` directly and waits on it |

Two notes that cost real time. **Steam launch options beat Proton's `user_settings.py` for
`WINEDLLOVERRIDES`** (`PROTON_LOG` there works, that does not) — use the prefix registry instead,
which needs neither a Steam restart nor the Properties dialog that crashes this rig. And
**REDlauncher is a Qt+CEF app**, the least reliable component in the stack: it failed to hand off
~10 times in a row. The shim removes it from every future test.

Evidence: `~/dgx-gaming-work/evidence/cp2077-optiscaler-nr-SUCCESS-*.log`.


#### The NR parameter contract — recovered from NVIDIA's own plugin

NBA 2K27 ships `data/streamline/sl.dlss_nr.dll` — **NVIDIA's own consumer of the NR snippet**, and
therefore the authoritative parameter list. It sits alongside `sl.interposer.dll`, `sl.dlss.dll`,
`sl.dlss_g.dll` and the three `nvngx_*` models: a complete shipping DLSS 5 integration on disk.
`strings` yields **60** `DLSSNR.*` keys. But the plugin is only one *caller* — the authority on what
is actually consumed is the **snippet**, `nvngx_dlssnr.dll`, which reads **61**. Checking both is
what kept the next paragraph honest.

Three-way diff — snippet (61 read) vs plugin (60 written) vs this project's forwarder (35 set):

- **Every one of the forwarder's 35 keys is real.** The snippet reads all of them. No fabrications.
- **`DLSSNR.GlobalToneStrength` is written by NVIDIA's own plugin but never read by the snippet** —
  dead or legacy in build 310.8.0.0. *Do not add it.*
- **`DLSSNR.ScalingRatio` is read by the snippet and written by nobody** — not by the plugin, not by
  us. Units are unknown (render÷output or output÷render), so it stays unset rather than guessed.
- **Never set (15 others, ignoring `SubrectBase*` which default to 0):** `Backbuffer`, `UI`,
  `UIAlpha`, `ControlMask`, `BidirectionalDistortionField` and their subrect width/height. All are
  *resources we do not have*, not values we forgot.

> ⚠️ **A draft of this section claimed `DLSSNR.Enabled` was "invented, set on faith".** That was
> wrong, and wrong in this log's most familiar way: asserting a negative from one source. It is
> absent from NVIDIA's plugin but **present in the snippet**, which is the component that actually
> reads it. Diffing against the caller instead of the consumer produced a confident falsehood in
> under five minutes. Check the consumer.

**What the tuning knobs reveal about the feature itself.** The full list includes
`SkinStructureStrength`, `LocalStructureStrength`, `GlobalToneStrength`, `LocalToneStrength`,
`Intensity`, `Style` and `UICorrection`. DLSS 5 Neural Rendering is a neural **appearance /
material-detail** pass — in NBA 2K27, transparently aimed at faces and skin. It is **not** an
upscaler and **not** a denoiser; it post-processes an existing DLSS-SR frame.
**Correct output should therefore look subtle**, which recalibrates the F10 A/B test: the absence of
a dramatic change is not evidence of failure. Any future verdict needs a screenshot pair, not an
impression.

#### Definitive dead ends — do not re-tread

- **Waiting for an R615/R616 Linux driver.** An R615 Linux **aarch64** NGX core *already exists*
  (615.41, shipped as the WSL payload inside NVIDIA's Windows-on-Arm package). Its exports are
  byte-identical to 610.57.04's and `grep -ci dlssnr` = **0**. NVIDIA ships the NR model **in games,
  not drivers** — so the version everyone is waiting for would not contain it.
- **Windows 11 on Arm on this hardware.** `nv_surface_woa.inf` binds only `2E03`/`2E06`/`2E13`, all
  SUBSYS-locked to Microsoft `0x1414`; GB10's `2E12` is absent. Secure Boot is enabled here and
  Windows refuses `bcdedit testsigning` under it. *Trap:* that package's `_nvngx.dll` reports as
  x86-64 but its `.hexpthk`/`.a64xrm` sections prove it is **ARM64EC** — FEX cannot execute it.
- **Windows VM with GPU passthrough.** Platform firmware mandates a 1:1 IOMMU identity mapping.
  Verified here: GPU alone in IOMMU group 20, `type = DMA`, two `direct` reserved regions;
  `echo identity > /sys/kernel/iommu_groups/20/type` → `Operation not permitted`. No hypervisor
  changes this.
- **The NGX OTA updater as a model source.** Its Streamline package list has no NR entry, and the
  Linux NGX core says so outright: *"unable to launch NGX Updater… Can only use files that have
  already been downloaded to the cache."*
- **Spoofing arch or driver version** (`DXVK_NVAPI_GPU_ARCH`, `DXVK_NVAPI_DRIVER_VERSION`). GB10
  already reports as `GB200`/`GB202`, and `NGXValidateSnippetMetaData` is unreachable from NVAPI.
  Nothing to gain.
- **Harvesting `_arm64_nvngx.dll` for Proton 11 ARM64.** Windows-bound (talks to `nvlddmkm.sys` via
  NVAPI, no Unix transport). And the diagnosis was wrong anyway: the bridge DLLs are already present
  in ARM64 prefixes — the actual gap is `nvapi64.dll`, blocked upstream in dxvk-nvapi's
  `meson.build`, which has **no aarch64 case at all**.
- **Streamline 2.14 / any public DLSS 5 SDK.** Streamline tops out at v2.12.0 and the DLSS SDK at
  v310.7.0, both 2026-06-23 — ten weeks before DLSS 5 shipped. The NR runtime is 310.8.x. No public
  header, feature enum, or struct layout exists.

#### The 580 pin is real — as *policy*

Correcting our own correction: the [DGX OS 7 User Guide](https://docs.nvidia.com/dgx/dgx-os-7-user-guide/additional_software.html),
**page updated 2026-09-05**, states verbatim that *"The DGX B300, DGX Spark, and DGX GB300 require
the Release 580 family of the NVIDIA open GPU kernel modules"* — and, same page, *"For driver
release 595 and later, upgrading to DGX OS 8 is recommended."* (DGX OS 8 has no public docs; the URL
404s.) So: the **repo** carries 590/595/610 for arm64 and **GB10 is listed in every
`supportedchips.html` from 580.173.02 through 610.57.04** (`NVIDIA GB10  2E12 10DE 21EC`), but
running one is **off NVIDIA's validation path for this product**. Hold an SSH session open from
another machine if you try it — the one documented 590 failure was recovered by `apt` downgrade over
SSH.

#### RTX Spark — what it actually is

**A separate consumer product, not an update for anything you own.**

| | DGX Spark (this rig) | RTX Spark |
|---|---|---|
| Silicon | GB10 Grace-Blackwell | **"RTX Spark N1X"** (NVIDIA + MediaTek) |
| Config | 20-core Grace, 6144 Blackwell, 128 GB | Laptop: same figures. Desktop: 18-core / 5120 / 64 GB |
| OS | DGX OS (Ubuntu 24.04) | **Windows 11, only** |
| DLSS | 4 + MFG (works today) | Spec table says **DLSS 5** |
| Ships | 2025 | **October 2026** |

**Same silicon?** *Probably a sibling die — but NVIDIA has never said so.* Ars Technica hedges:
*"appears to be a consumer rebrand for the silicon Nvidia launched… as the DGX Spark"* — the
reporter's words, not NVIDIA's. Memory speeds already differ (DGX ~273 GB/s vs RTX Spark ~300 GB/s),
so they are at minimum not identical parts. Treat as strong inference, not fact.

**What it implies for us:** it kills "the hardware can't do it", and proves NVIDIA maintains a
modern DLSS-capable **Windows-on-Arm WDDM** driver for Grace-Blackwell-class silicon. It implies
nothing else — different SKU, different OS, different driver stack, no upgrade path, and not one
word about existing DGX Spark owners. **If anything it makes the Linux outlook worse:** NVIDIA's
DLSS-5-era Arm investment is visibly landing on Windows first.

#### DLSS 5 tooling — real or slop?

~150 "DLSS 5" repos appeared 2026-08-28 → 09-04. **Every one depends on a leaked,
Discord-distributed `nvngx_dlssnr.dll`** (build 310.8.x). That is a legal and supply-chain hazard,
not a dependency — **do not download one.**

- **`jlrouzies-fr/DLSS5-Feeder`** — real, active, well-run (767★), and useless here. Windows PE
  throughout. Its own Linux user documents why it can't reach Proton: *"winevulkan does not
  implement PE Vulkan layers… Verified on Proton 11.0, Experimental and proton-ge-custom."*
- **`Zonnery/dlss5-nr-player`** — real expert C++, and it makes our case *worse*: it hardcodes
  `kVerifiedOn = 61656u; // 616.56`, i.e. first-hand evidence that NR is an **R616-era** capability.
  Supports B1.
- **`ccoredesenvolvimento/dlss5-linux-bridge`** — real reverse-engineering, dead project (one
  commit, no releases), D3D12-only and x86-64-only. ARM64 mentioned nowhere.

#### Clean up after every experiment

Test rigs accumulate silent contaminants. Each of these was left behind in one session and only
found by an explicit audit — **any of them would have corrupted a later result**:

| Leftover | Why it matters | Remove with |
|---|---|---|
| `dxgi.dll` (ReShade) in a game dir | Silently injects into **every** future run of that title — a benchmark would measure ReShade too | delete it; keep a copy outside the game |
| `/usr/lib/aarch64-linux-gnu/nvidia/wine/` | Hand-made, unmanaged by any package, and **changes what the x86-64 Proton resolves** | `sudo rm -rf` once the NGX experiment concludes |
| `compatdata/test*` prefixes | ~300 MB each; three of them were sitting unnoticed | `rm -rf` |
| Stub `.so` files named like NGX snippets | Can be mistaken for NVIDIA artifacts — this nearly happened | delete; verify provenance via `strings … /dvs/p4/build/` |

**Audit before trusting any new measurement**, not after.

#### Experiments worth running

#### A · NGX gate probe — **RUN 2026-09-05. The gate is NOT GPU architecture.**

Probed the ARM64 NGX core directly on GB10 (CUDA init → `NVSDK_NGX_CUDA_Init` → metadata
validation), with `__NGX_LOG_LEVEL=2`. No game and no leaked binary required. The core's own log:

```
[NGXValidateSnippetMetaData:1509] NGX CORE API version : 0x15, Snippet requires at least : 0x0
[NGXValidateSnippetMetaData:1513] GPU architecture : 0x7FFFFFF, Snippet expects at least : 0x0
[NGXValidateSnippetMetaData:1528] Driver support flags : 0xF(SEAMLESS_OTA|LINUX_EXTENDED_DRIVER_
                                  VERSIONS|API_SPECIFIC_POPULATE_PARAMS|REQUIRE_CMSID)
[NGXValidateSnippetMetaData:1556] Driver version : 580.173.2, Snippet expects at least : 0.0
[NGXSecureLoadFeature:1142]       unable to read the deny list. Assuming that the feature is allowed.
```

**Findings, in order of importance:**

1. **GB10 reports `GPU architecture : 0x7FFFFFF`** — 2²⁷−1, a max/wildcard value — stable across
   runs and independent of which snippet is present. **No snippet could ever trip the
   `Snippet requires newer GPU %X > %X` check on this hardware.** The hard-architecture-gate theory
   is dead. Whether this is GB10's true arch ID or a permissive "unknown" default, the effect is the
   same: arch does not gate here.
2. **`NGX CORE API version : 0x15`**, driver 580.173.2, and `SEAMLESS_OTA` +
   `LINUX_EXTENDED_DRIVER_VERSIONS` support flags — the Linux NGX does support OTA snippet updates.
3. **The real blocker is snippet architecture.** The aarch64 NGX core `dlopen`s snippets; handed the
   genuine NVIDIA-signed **x86-64** `libnvidia-ngx-dlss.so.310.7.0`, it fails with
   `failed to load signed snippet - Unable to find correct signature ELF section` — because an
   aarch64 loader cannot load an x86-64 ELF at all. It needs **aarch64 snippets, which NVIDIA does
   not ship** (see B).
4. **This explains the long-standing "DLSS silently does nothing for native ARM64 binaries" report**
   that started this project. Native aarch64 apps ask the aarch64 NGX core for a snippet that does
   not exist in that architecture. x86-64-under-FEX works because Proton uses the *Windows PE*
   snippets inside the prefix, which the driver does ship.
5. **There is a deny list** at `/usr/share/nvidia/ngx` (absent here; the core logs
   *"unable to read the deny list. Assuming that the feature is allowed."*). **TODO:** check whether
   a populated deny list exists on a stock DGX OS image — that is the one remaining place an
   explicit GB10 feature block could hide.

> ⚠️ **Don't be fooled by stub snippets.** Building a fake `libnvidia-ngx-dlss.so` that exports the
> metadata getters makes the validator run and print the driver's values — useful, and how the arch
> number above was obtained — but such a file is **not** an NVIDIA artifact. Anything named like an
> NGX snippet should be checked with `file` and `strings` for a `/dvs/p4/build/...` provenance path
> before being treated as evidence.

#### C · Inline hooking under FEX — **RUN 2026-09-05. IT WORKS.**

The biggest untested risk in [Path A](#the-one-surviving-path--and-why-it-is-still-a-long-shot) was
whether runtime code patching survives FEX's JIT — the mechanism ReShade, Detours and MinHook all
rely on. If FEX kept executing stale translated code after a hook was installed, the whole route
would be dead before the model even mattered.

Tested with a **self-contained 30-line Windows PE** (no third-party code), built with mingw-w64
unpacked locally from Ubuntu's archive, run under Proton 11's Wine via `FEXBash`:

```
target=0000000140001534 replacement=00000001400014d4 rel32=-101
pre-hook  target()=0xAAAA   first bytes: 55 48 89
patched (5-byte E9 rel32); first bytes now: E9 9B FF
post-hook target()=0xBBBB
RESULT: HOOK WORKS - runtime code patching takes effect under this translator
```

**FEX correctly invalidates its translation cache on self-modifying code.** Reproducible across
runs; Box64 behaves identically. **This risk is retired** — hook-based injection is not the thing
that will stop Path A.

> **Two false negatives this test produced first — both mine, both instructive.** The initial
> version patched a 12-byte `mov rax,imm64; jmp rax` over an 11-byte `target()` whose neighbour
> `replacement()` sat 11 bytes away at `-O0`, so the patch **clobbered its own jump destination**
> and the program looped. It failed *identically under FEX and Box64* — which is what exposed it: a
> genuine translator bug would not reproduce byte-for-byte across two unrelated JITs. **When two
> independent implementations fail the same way, suspect the test.** The fix was a 5-byte
> `E9 rel32` (what real hook libraries use) plus an explicit in-test padding assertion that aborts
> with `TEST INVALID` rather than reporting a bogus result.

#### D · NGX forwarder under FEX — **RUN 2026-09-05. IT LOADS AND EXECUTES.**

The second FEX-specific risk: does the DLSS-NR forwarder shim work under translation? Built
**from reviewed source** (93 lines, audited — no network, no file writes, no process spawn, no
registry access; it is `LoadLibraryEx` + `GetProcAddress` + four forwarded calls) with mingw-w64
unpacked locally from Ubuntu's archive. **Their prebuilt binary was never executed**; our build came
out at 92,000 bytes against their released 91,648, which corroborates the binary matches the source.

```
step2 loaded at 00006fffff250000
step3 nrfwd_init/create/evaluate/release   all resolved
step4 nrfwd_evaluate(NULL,NULL,NULL) -> 0 (guarded path executed correctly)
RESULT: FORWARDER LOADS AND EXECUTES UNDER THIS TRANSLATOR (4/4 exports)
```

Combined with [test C](#c--inline-hooking-under-fex--run-2026-09-05-it-works), **both FEX-specific
risks in Path A are now retired.** What remains untested is the part needing the proprietary model:
whether a 165 MB CUDA-bearing PE drives `nvcuda.dll` through FEX → vkd3d-proton → NVX.

#### E · ReShade under FEX — **RUN 2026-09-06. FULL INJECTION CHAIN WORKS.**

Re-run properly, as ReShade 6.8.0.2155 dropped in as `dxgi.dll` in **PEAK** (AppID 3527290 —
Windows-only depot, 1.45 GiB, explicit `PEAK using DX12` launch option), launched via
`steam -applaunch 3527290 -force-d3d12` on GB10, under **Proton Experimental
`experimental-11.0-20260903b-x86_64`** — Steam's default, since no compat tool was pinned. That is
an 11.0-branch x86-64 build, so it is representative of the Path A stack, but the result is
attributable to Experimental and **not** to `proton-11.0-2c` specifically. (Caught by
`tools/game-run.sh`'s pre-flight on its first use, which reads the actual Proton out of the prefix's
`config_info` rather than trusting intent. **TODO:** re-run pinned to `proton_11` to confirm it
carries over.) From `ReShade.log`:

```
Initializing crosire's ReShade version '6.8.0.2155' (64-bit)
  loaded from 'S:\...\PEAK\dxgi.dll' into 'S:\...\PEAK\PEAK.exe'
Registering hooks for 'user32.dll' ...        > Found 21 match(es). Installing ...
Registering hooks for 'd3d12.dll' / 'dxgi.dll' ...
Redirecting CreateDXGIFactory2(...)
Installing export hooks for 'dxgi.dll' ...    > Found 5 match(es). Installing ...
Installing delayed hooks for 'd3d12.dll' (Just loaded via LoadLibrary('d3d12.dll')) ...
Redirecting D3D12CreateDevice(...)
Searching for add-ons (*.addon, *.addon64) in 'S:\...\PEAK' ...      ← the addon API
Redirecting ID3D12Device::CreateCommandQueue(...)   x5                ← COM vtable hooks
Redirecting IDXGIFactory2::CreateSwapChainForHwnd(...)
Recreated runtime environment on runtime ... ('ReShade.ini').
```

**Every layer of the injection chain functions under FEX**: DLL proxying, IAT/export hooking,
delayed hooking of a `LoadLibrary`-loaded module, D3D12 device-creation interception, **COM vtable
hooking on a live `ID3D12Device`**, swapchain interception, and full effect-runtime init. One
harmless warning (`IDirectInput8W::CreateDevice ... 0x80040154`, a controller class registration,
unrelated).

Critically, `Searching for add-ons (*.addon, *.addon64)` is **the exact load path
`dlssnr-linux.addon64` uses**. The addon API is live under FEX.

> This supersedes an earlier **inconclusive** result where a standalone `LoadLibraryW` of
> `ReShade64.dll` returned `ERROR_DLL_INIT_FAILED` under both FEX *and* Box64. That was the method,
> exactly as suspected — ReShade refuses a bare load outside a Direct3D host and is fine when
> proxied into a real renderer. Recording it as a FEX failure would have been wrong.

**Bonus:** this also closes the standing PEAK **TODO** — it had only ever been tested on native
Vulkan (crashy). It runs under **DX12/VKD3D**.

#### E-old · ReShade standalone — superseded, see above

ReShade 6.8.0.2155 (verified genuine: `crosire's ReShade post-processing injector`, extracted intact
from the official reshade.me installer — PE byte-complete, all imports satisfiable in-prefix) fails a
standalone `LoadLibraryW` with `ERROR_DLL_INIT_FAILED` (1114) — **identically under FEX and Box64.**

Per the [lesson from test C](#c--inline-hooking-under-fex--run-2026-09-05-it-works), identical
failure across two unrelated JITs points at the method, not the translator. ReShade is designed to be
loaded *as* `dxgi.dll` by a Direct3D application; refusing a bare standalone load is normal injector
behaviour. **This is not evidence that ReShade fails under FEX**, and must not be recorded as such.
**TODO:** re-test properly with ReShade as `dxgi.dll` in a real DX12 title.

#### B · Public DLSS SDK ARM64 artifacts — **RUN 2026-09-05. There are none.**

[NVIDIA/DLSS](https://github.com/NVIDIA/DLSS) latest release **v310.7.0** (2026-06-23), 97 files:

```
lib/ platform dirs : lib/Linux_x86_64, lib/Windows_x86_64     ← no aarch64, no arm64
snippets shipped   : nvngx_dlss.dll, nvngx_dlssd.dll, nvngx_dlssg.dll
nvngx_dlssnr       : 0 occurrences                            ← no neural-rendering snippet at all
```

NVIDIA [announced ARM DLSS support in 2021](https://developer.nvidia.com/blog/nvidia-dlss-sdk-adds-linux-and-arm-support/).
**No ARM artifact has ever shipped in the public SDK.** Recorded as a documented dead lead.

Also confirms NR is **leak-only** today: it is absent from the public SDK *and* from the driver
(`strings libnvidia-ngx.so.580.173.02 | grep -c dlssnr` → `0`), while the 580 Linux NGX feature
table contains only `SuperSampling` and `SuperSamplingDenoising`.
- **C · A/B driver 610.43.02 for Vulkan/gaming performance.** Orthogonal to DLSS, and the lead with
  actual payoff for this log. Clean path, prebuilt modules, Secure Boot intact, `apt` downgrade is
  the escape hatch. **TODO.**

**Watch list, in dependency order:** an R615/R616 **Unix** driver appears →
it ships `nvngx_dlssnr` for Linux → GB10 is not SKU-gated out → a Vulkan NR path exists.
Until step one, there is nothing to test.
