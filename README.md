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
