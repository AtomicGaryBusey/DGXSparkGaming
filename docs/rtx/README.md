# RTX Spark deep dive

Everything specific to the **RTX Spark**: NVIDIA's N1X (a GB10-family part) in Windows 11 on Arm
machines. AGB's unit is a Microsoft Surface Laptop Ultra. Windows runs x86 games itself, through
Microsoft's **Prism** emulator. There is no Wine, Proton, DXVK, VKD3D, FEX or Box64, so none of
the DGX Spark's translator findings apply here by default.

**This is not a fixed platform.** RAM, the system/GPU memory split, the power envelope and each
program's Prism settings can all differ between units and between runs. Every result here
carries its conditions (see [`SETUP.md`](SETUP.md)), and a result without them is not comparable.

| File | What is in it |
|---|---|
| [`RESULTS.md`](RESULTS.md) | **Per-title results.** Same table shape as the DGX Spark's, plus the conditions that vary here: Prism flags, memory split and power. No games tested yet. |
| [`SETUP.md`](SETUP.md) | The measured machine, the conditions to record with every result (and the commands that read them), how to set and prove a Prism mode, and known hazards. |
| [`TOOLING.md`](TOOLING.md) | Each DGX Spark tool, test and telemetry source mapped to its Windows equivalent, the gaps, and the plan to close them. |
| [`PRISM.md`](PRISM.md) | What the probes found about Prism: x87, CPUID, OpenGL, hooking, self-modifying code, memory ordering, and what each per-program emulation setting measurably changes. |

Hardware facts: [`../SPARK-PLATFORM.md`](../SPARK-PLATFORM.md) (RTX Spark section). First-day
write-up with full provenance: [`../../notes/2026-12-01-rtx-spark-day1.md`](../../notes/2026-12-01-rtx-spark-day1.md).
Raw evidence: [`../../evidence/2026-12-01-rtx-spark-day1/`](../../evidence/2026-12-01-rtx-spark-day1/).
Titles and probes measured on both platforms: [`../COMPARISON.md`](../COMPARISON.md).

The Prism tooling (`Set-PrismFlags.ps1` and friends) lives in the separate, public
[Windows-on-ARM-Tools](https://github.com/AtomicGaryBusey/Windows-on-ARM-Tools) repo, checked out
here as the submodule `tools/Windows-on-ARM-Tools/`.

**Phrasing rule** (shared with the DGX side): a title that works on RTX Spark shows that a DGX
Spark failure is not intrinsic to the title on this GPU family. It does not say which DGX layer is
at fault.
