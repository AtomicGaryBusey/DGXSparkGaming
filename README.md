# Gaming on the Spark platforms (DGX Spark and RTX Spark)

> **Unofficial, not-for-profit fan project — not affiliated with NVIDIA or Microsoft.**
> This is an independent compatibility log and toolset for hardware its authors own. It is not
> affiliated with, endorsed by, or connected to NVIDIA Corporation, Microsoft Corporation, HP Inc.,
> Valve Corporation or Canonical Ltd. No money is made from it. NVIDIA, DGX, DGX Spark, RTX,
> GeForce, CUDA, Grace and Blackwell are trademarks of NVIDIA Corporation; Microsoft, Windows and
> Surface are trademarks of Microsoft Corporation. They are used here only to identify the hardware
> and software being tested. Full notice: [`NOTICE`](NOTICE).

### Why this exists

NVIDIA's GB10 family of ARM64 chips now ships in two very different machines. The **DGX Spark** is
sold as an AI developer box running Linux; the **RTX Spark** is a Windows laptop. Neither runs x86
PC games natively: every Windows game goes through an x86-to-ARM64 translator first. Almost nobody
has characterised either machine for gaming.

This log exists so that someone who owns one can find out **what actually runs, and why**, without
repeating a week of somebody else's dead ends. Everything here depends on NVIDIA's ecosystem, and
that dependency is honoured by respecting their IP, saying plainly what this is, and reporting
defects upstream with reproducers rather than complaining about them here. See [`NOTICE`](NOTICE).

## Which machine do you have?

| You have | Read | In one line |
|---|---|---|
| **DGX Spark**, or the spec-identical **HP ZGX Nano G1n** (DGX OS, Linux) | **[`docs/dgx/`](docs/dgx/)** — start with [`RESULTS.md`](docs/dgx/RESULTS.md) for per-title results, [`SETUP.md`](docs/dgx/SETUP.md) to build the stack | Steam under FEX; games through Proton, DXVK / VKD3D-Proton and the FEX or Box64 translator. Every unit is the same machine, so a result here applies to all of them |
| **RTX Spark** laptop (Windows 11 on Arm) | the RTX Spark deep dive, [`docs/rtx/`](docs/rtx/README.md): results, setup and conditions, and what the probes found about Prism. Day-one write-up: [`notes/2026-12-01-rtx-spark-day1.md`](notes/2026-12-01-rtx-spark-day1.md) | Windows runs x86 games itself, through Microsoft's **Prism** translator, with per-program emulation settings. Units vary (memory split, power), so every result carries its conditions |

Hardware facts for both live in one place: **[`docs/SPARK-PLATFORM.md`](docs/SPARK-PLATFORM.md)**.

## What the two share, and what does not carry over

| | DGX Spark | RTX Spark |
|---|---|---|
| Chip | GB10 (ARM64 CPU + Blackwell GPU) | a GB10-family part with a different PCI ID; same CPU family, see [`SPARK-PLATFORM.md`](docs/SPARK-PLATFORM.md) |
| OS | DGX OS (Ubuntu-based Linux) | Windows 11 on Arm |
| How x86 game code runs | **FEX** or **Box64**, inside **Wine/Proton** | **Prism**, built into Windows |
| How graphics reach the GPU | DirectX → **DXVK / VKD3D-Proton** → Vulkan → NVIDIA's Linux driver | DirectX / OpenGL / Vulkan → NVIDIA's Windows driver, no translation layer |
| Fixed or variable | **fixed**: every unit is identical | **variable**: memory split, power mode and per-program Prism settings change results |

On both, the GPU's shaders run natively; only the CPU side of a game is translated. What does
**not** carry over: every translator finding (FEX, Box64, Prism), and every Wine/Proton finding.
They are facts about software, and the two machines run different software.

**How to read a result that differs between them.** A game that works on one platform and fails on
the other shows that the failure is **not intrinsic to the game on this GPU family**. It does not
say which layer on the failing side is at fault; that takes a bisection on that side. Titles and
probes measured on both are collected in [`docs/COMPARISON.md`](docs/COMPARISON.md).

## Headline findings

**DGX Spark** (details and evidence in [`docs/dgx/`](docs/dgx/)):
- **DirectX 9/10/11 games through DXVK are the reliable sweet spot.** DX12 (VKD3D-Proton) and
  native Vulkan are hit-or-miss. [Tested by AGB](docs/dgx/RESULTS.md#tested-by-agb) has 59 working
  titles and [Known Issues](docs/dgx/RESULTS.md#known-issues) 20 failures, each recorded with what is
  known about its cause, including where that is still "unknown".
- **Use an x86-64 Proton, never the ARM64 build** — the ARM64 one has no Steam client to talk to and
  loses DLSS. [Which Proton](docs/dgx/PROTON.md#which-proton-on-arm64).
- **32-bit OpenGL cannot get a pixel format under FEX** (0 of 320), but can under Box64 (320 of 320),
  which is why Quake 4 plays under Box64 and not FEX. The open threads are in
  [`docs/OPEN-QUESTIONS.md`](docs/OPEN-QUESTIONS.md).
- **DLSS 4 with multi-frame generation works; DLSS 5 neural rendering does not**, by either route
  tried. The full investigation: [`DLSS5.md`](docs/dgx/DLSS5.md).

**RTX Spark** (first measured 2026-12-01; probe results, no games yet —
[`notes/2026-12-01-rtx-spark-day1.md`](notes/2026-12-01-rtx-spark-day1.md)):
- **32-bit OpenGL works**, served by NVIDIA's own driver (236 of 260 formats; the 24 refused are
  Windows' bitmap-only formats). That is the precondition the id Tech 4 games fail under FEX on the
  DGX Spark.
- **Prism's default x87 floating point is a 64-bit approximation**, as Microsoft documents. The
  per-program setting *Disable floating point optimization* makes it match the Intel manual on all
  7 precision checks and all 9 status-flag checks this repo has.
  **None of the presets, not even *Very strict*, turns on 80-bit x87**, so for old x87 games set
  *Disable floating point optimization* on its own
  ([flag matrix](evidence/2026-12-01-rtx-spark-day1/flag-matrix/README.md)).
- **Inline hooking of Windows' graphics DLLs works under Prism from 64-bit (x64) programs**, the
  technique ReShade and OptiScaler depend on. This shows the technique works; it does not show
  those tools run.
- **A 64-bit program that rewrites the very next instruction and runs straight into it gets the old
  code under Prism's Default settings** (the Intel manual requires the new code to run; no x86
  hardware was measured here). The 32-bit build of the same
  probe is correct, and *Strict self-modifying code support* (or the Strict / Very strict presets)
  fixes it. Measured with a probe, three runs; whether any shipping game does this is untested
  ([flag matrix](evidence/2026-12-01-rtx-spark-day1/flag-matrix/README.md)).
- Prism's per-program emulation settings can be set and verified from a script
  ([`Set-PrismFlags.ps1`](https://github.com/AtomicGaryBusey/Windows-on-ARM-Tools/blob/v0.1.0/prism-flags/Set-PrismFlags.ps1), from the separate
  [Windows-on-ARM-Tools](https://github.com/AtomicGaryBusey/Windows-on-ARM-Tools) repo), and all 15 of their registry
  names are mapped to the dialog's options, measured
  ([survey](evidence/2026-12-01-rtx-spark-day1/prism-dialog-survey.tsv)).

## How this log works

Every claim here is meant to be checkable, and corrections stay visible rather than being edited
away. The method, the tools that enforce it and the open work:

> **Tooling:** every script in `tools/` is documented in **[`tools/README.md`](tools/README.md)** — organised by what you are trying to do, with the specific mistake each one exists to prevent.
>
> **Open questions:** **[`docs/OPEN-QUESTIONS.md`](docs/OPEN-QUESTIONS.md)** — what is settled, what is open (ranked, each with its next concrete step), what has been ruled out, and every correction this log has published. Start there if you are picking the work up.
>
> **Evidence:** **[`evidence/`](evidence/)** — run manifests and engine logs behind the claims, each recording which translator actually executed it. **[`workflows/`](workflows/)** holds the multi-agent research scripts; their outputs are in [`notes/`](notes/).
>
> **Diagnostics:** **[`docs/DIAGNOSTICS.md`](docs/DIAGNOSTICS.md)** maps every log, dump and crash artifact the DGX stack produces — per engine, per layer — with the failure signatures we have actually hit and what each one means. Most of it applies to any Proton-on-ARM64 setup. `tools/find-logs.sh <appid>` prints the live paths for a given title.

## Moved sections

The DGX Spark material that used to fill this page moved, **unchanged**, into [`docs/dgx/`](docs/dgx/)
on 2026-12-01. Links to its old sections still land here, and each row points to where it lives now.

| Section (old link target) | Now in |
|---|---|
| <a name="status"></a>Status | [`SETUP.md`](docs/dgx/SETUP.md#status) |
| <a name="stack-currency-2026-09-05"></a>Stack Currency (2026-09-05) | [`SETUP.md`](docs/dgx/SETUP.md#stack-currency-2026-09-05) |
| <a name="dlss-5-status-2026-09-05-corrected-same-day"></a><a name="b1--no-r615r616-linux-driver-exists--stands"></a><a name="b2--gb10-is-pinned-to-the-580-branch--dead-this-was-our-error"></a><a name="b3--dlss-5-is-scoped-to-geforce-rtx-50--stands-but-the-reasoning-was-wrong"></a><a name="b4--dxvk-nvapi-lacks-streamline-214--wrong-layer-replaced-by-b4"></a><a name="the-four-gates-that-actually-matter"></a><a name="the-one-surviving-path--and-why-it-is-still-a-long-shot"></a><a name="path-a-progress--2026-09-06"></a><a name="the-last-untested-step--and-what-the-harness-proved"></a><a name="path-a-executed--2026-09-06-cyberpunk-2077-on-gb10"></a><a name="the-deadlock-is-reshades-not-dlss-5s--bisected-2026-09-06"></a><a name="escaping-reshade--optiscaler-built-from-source-on-arm64-2026-09-07"></a><a name="optiscaler-runs-on-gb10--but-nr-does-not-apply-per-frame-2026-09-07"></a><a name="the-bug-that-cost-three-launches-clang--dynamic-msvc-crt-vs-wines-builtin"></a><a name="the-working-configuration-cyberpunk-2077-2026-09-07"></a><a name="the-nr-parameter-contract--recovered-from-nvidias-own-plugin"></a><a name="definitive-dead-ends--do-not-re-tread"></a><a name="the-580-pin-is-real--as-policy"></a><a name="rtx-spark--what-it-actually-is"></a><a name="dlss-5-tooling--real-or-slop"></a><a name="clean-up-after-every-experiment"></a><a name="experiments-worth-running"></a><a name="a--ngx-gate-probe--run-2026-09-05-the-gate-is-not-gpu-architecture"></a><a name="c--inline-hooking-under-fex--run-2026-09-05-it-works"></a><a name="d--ngx-forwarder-under-fex--run-2026-09-05-it-loads-and-executes"></a><a name="e--reshade-under-fex--run-2026-09-06-full-injection-chain-works"></a><a name="e-old--reshade-standalone--superseded-see-above"></a><a name="b--public-dlss-sdk-arm64-artifacts--run-2026-09-05-there-are-none"></a>&nbsp;&nbsp;DLSS 5 Status (2026-09-05, corrected same day) | [`DLSS5.md`](docs/dgx/DLSS5.md#dlss-5-status-2026-09-05-corrected-same-day) |
| <a name="which-proton-on-arm64"></a><a name="why-the-arm64-build-loses-dlss-diagnosed-on-this-rig-2026-09-05"></a><a name="proton-110-x86-64--confirmed-running-on-gb10-2026-09-05"></a><a name="making-proton-110-arm64-selectable-at-all"></a><a name="ab-result-proton-110-arm64-does-not-run-on-this-rig-tested-2026-09-05"></a><a name="proton-11-regression-on-half-life-2-2026-09-05"></a>&nbsp;&nbsp;Which Proton on ARM64 | [`PROTON.md`](docs/dgx/PROTON.md#which-proton-on-arm64) |
| <a name="driver-branch-policy"></a>&nbsp;&nbsp;Driver Branch Policy | [`SETUP.md`](docs/dgx/SETUP.md#driver-branch-policy) |
| <a name="rootfs-driver-drift-re-sync-after-every-host-driver-bump"></a>&nbsp;&nbsp;RootFS driver drift (re-sync after every host driver bump) | [`SETUP.md`](docs/dgx/SETUP.md#rootfs-driver-drift-re-sync-after-every-host-driver-bump) |
| <a name="system-info"></a>System Info | [`SETUP.md`](docs/dgx/SETUP.md#system-info) |
| <a name="architecture"></a>Architecture | [`SETUP.md`](docs/dgx/SETUP.md#architecture) |
| <a name="prerequisites-checklist"></a>Prerequisites Checklist | [`SETUP.md`](docs/dgx/SETUP.md#prerequisites-checklist) |
| <a name="status-on-the-test-rig-hp-zgx-nano-g1n--2026-06-18"></a>&nbsp;&nbsp;Status on the test rig (HP ZGX Nano G1n — 2026-06-18) | [`SETUP.md`](docs/dgx/SETUP.md#status-on-the-test-rig-hp-zgx-nano-g1n--2026-06-18) |
| <a name="update--2026-09-05-stack-refresh"></a>&nbsp;&nbsp;Update — 2026-09-05 (stack refresh) | [`SETUP.md`](docs/dgx/SETUP.md#update--2026-09-05-stack-refresh) |
| <a name="tools"></a>Tools | [`SETUP.md`](docs/dgx/SETUP.md#tools) |
| <a name="setup-steps"></a>Setup Steps | [`SETUP.md`](docs/dgx/SETUP.md#setup-steps) |
| <a name="step-1-fix-vulkan-support-requires-reboot"></a>&nbsp;&nbsp;Step 1: Fix Vulkan Support (requires reboot) | [`SETUP.md`](docs/dgx/SETUP.md#step-1-fix-vulkan-support-requires-reboot) |
| <a name="step-2-install-fex-emu-and-steam"></a>&nbsp;&nbsp;Step 2: Install FEX-Emu and Steam | [`SETUP.md`](docs/dgx/SETUP.md#step-2-install-fex-emu-and-steam) |
| <a name="step-3-build-box64-from-source-cortex-x925-optimized"></a>&nbsp;&nbsp;Step 3: Build Box64 from Source (Cortex-X925 optimized) | [`SETUP.md`](docs/dgx/SETUP.md#step-3-build-box64-from-source-cortex-x925-optimized) |
| <a name="step-4-configure-steam-for-gaming"></a>&nbsp;&nbsp;Step 4: Configure Steam for Gaming | [`SETUP.md`](docs/dgx/SETUP.md#step-4-configure-steam-for-gaming) |
| <a name="arm64-compatibility-guidelines"></a>ARM64 Compatibility Guidelines | [`COMPATIBILITY.md`](docs/dgx/COMPATIBILITY.md#arm64-compatibility-guidelines) |
| <a name="what-works-best"></a>&nbsp;&nbsp;What Works Best | [`COMPATIBILITY.md`](docs/dgx/COMPATIBILITY.md#what-works-best) |
| <a name="what-breaks"></a>&nbsp;&nbsp;What Breaks | [`COMPATIBILITY.md`](docs/dgx/COMPATIBILITY.md#what-breaks) |
| <a name="key-environment-variables-auto-set-by-proton"></a>&nbsp;&nbsp;Key Environment Variables (auto-set by Proton) | [`COMPATIBILITY.md`](docs/dgx/COMPATIBILITY.md#key-environment-variables-auto-set-by-proton) |
| <a name="troubleshooting-tips"></a>&nbsp;&nbsp;Troubleshooting Tips | [`COMPATIBILITY.md`](docs/dgx/COMPATIBILITY.md#troubleshooting-tips) |
| <a name="game-compatibility"></a>Game Compatibility | [`RESULTS.md`](docs/dgx/RESULTS.md#game-compatibility) |
| <a name="why-dlss-4-matters"></a>&nbsp;&nbsp;Why DLSS 4 Matters | [`RESULTS.md`](docs/dgx/RESULTS.md#why-dlss-4-matters) |
| <a name="tested-by-agb"></a>&nbsp;&nbsp;Tested by AGB | [`RESULTS.md`](docs/dgx/RESULTS.md#tested-by-agb) |
| <a name="community-reported-working"></a>&nbsp;&nbsp;Community-Reported Working | [`RESULTS.md`](docs/dgx/RESULTS.md#community-reported-working) |
| <a name="likely-to-work-dlss-4-mfg--proton-goldplatinum-unconfirmed-on-spark"></a>&nbsp;&nbsp;Likely to Work (DLSS 4 MFG + Proton Gold/Platinum, unconfirmed on Spark) | [`RESULTS.md`](docs/dgx/RESULTS.md#likely-to-work-dlss-4-mfg--proton-goldplatinum-unconfirmed-on-spark) |
| <a name="known-issues"></a><a name="access-violation--root-caused-to-box64-2026-09-08"></a><a name="box64-bug-2-the-fsavefnstenv-tag-word-is-written-stack-relative-2026-09-08"></a><a name="the-id-tech-4-x87-failure-measured-2026-09-07"></a>&nbsp;&nbsp;Known Issues | [`RESULTS.md`](docs/dgx/RESULTS.md#known-issues) |
| <a name="compatibility-test-plan"></a>&nbsp;&nbsp;Compatibility Test Plan | [`RESULTS.md`](docs/dgx/RESULTS.md#compatibility-test-plan) |
| <a name="installed--not-yet-tested"></a><a name="id-tech-4-family--installed-and-armed-2026-09-07-awaiting-a-per-jit-run"></a>&nbsp;&nbsp;Installed — Not Yet Tested | [`RESULTS.md`](docs/dgx/RESULTS.md#installed--not-yet-tested) |
| <a name="downloading--not-yet-installed"></a>&nbsp;&nbsp;Downloading / Not Yet Installed | [`RESULTS.md`](docs/dgx/RESULTS.md#downloading--not-yet-installed) |
| <a name="known-not-to-launch"></a>&nbsp;&nbsp;Known Not to Launch | [`RESULTS.md`](docs/dgx/RESULTS.md#known-not-to-launch) |
| <a name="other-game-clients-on-arm64"></a>Other Game Clients on ARM64 | [`COMPATIBILITY.md`](docs/dgx/COMPATIBILITY.md#other-game-clients-on-arm64) |
| <a name="confirmed-working-on-arm64"></a>&nbsp;&nbsp;Confirmed Working on ARM64 | [`COMPATIBILITY.md`](docs/dgx/COMPATIBILITY.md#confirmed-working-on-arm64) |
| <a name="likely-to-work-manual-setup-required"></a>&nbsp;&nbsp;Likely to Work (manual setup required) | [`COMPATIBILITY.md`](docs/dgx/COMPATIBILITY.md#likely-to-work-manual-setup-required) |
| <a name="known-not-to-work"></a>&nbsp;&nbsp;Known Not to Work | [`COMPATIBILITY.md`](docs/dgx/COMPATIBILITY.md#known-not-to-work) |
| <a name="native-arm64-games-no-translation-overhead"></a>Native ARM64 Games (No Translation Overhead) | [`COMPATIBILITY.md`](docs/dgx/COMPATIBILITY.md#native-arm64-games-no-translation-overhead) |
| <a name="display-notes"></a>Display Notes | [`COMPATIBILITY.md`](docs/dgx/COMPATIBILITY.md#display-notes) |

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
