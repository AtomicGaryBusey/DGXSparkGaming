# DGX Spark deep dive

Everything specific to the **DGX Spark** (and the spec-identical HP ZGX Nano G1n): GB10 on DGX OS,
with x86 games running through Proton/Wine and the FEX or Box64 translators. Every DGX Spark is
the same machine, so a result here applies to all of them (see
[`../SPARK-PLATFORM.md`](../SPARK-PLATFORM.md)).

These files were the body of the top-level [`README.md`](../../README.md) until 2026-12-01. They
were moved verbatim, so dates in them are the dates things were found.

| File | What is in it |
|---|---|
| [`RESULTS.md`](RESULTS.md) | **Per-title results**: Tested by AGB, Known Issues (with root-cause diagnoses), community reports, the test plan, and what is installed but untested. `tools/signature-check.sh` reads this file. |
| [`SETUP.md`](SETUP.md) | Status and stack versions, driver branch policy, RootFS drift, system info, the prerequisites checklist, the tools overview, and the setup steps. |
| [`PROTON.md`](PROTON.md) | Which Proton to use on ARM64, and the measurements behind that. |
| [`DLSS5.md`](DLSS5.md) | The DLSS 5 investigation: every gate, path, dead end and correction. |
| [`COMPATIBILITY.md`](COMPATIBILITY.md) | What works and what breaks on ARM64, other game clients, native ARM64 games, display notes. |

Open work: [`../OPEN-QUESTIONS.md`](../OPEN-QUESTIONS.md). Where logs live: [`../DIAGNOSTICS.md`](../DIAGNOSTICS.md).
The RTX Spark, a different platform (Windows 11 and Microsoft Prism), has its own deep dive in `docs/rtx/`.
