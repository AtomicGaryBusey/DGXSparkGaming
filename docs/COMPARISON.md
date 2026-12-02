# DGX Spark vs RTX Spark: the same questions, both platforms

Each platform fills **only its own columns**, from its own evidence: the DGX Spark session fills
FEX / Box64 / qemu, and the RTX Spark session fills Prism. A cell marked "—" has not been filled
yet; it does not mean "no result".

**Reading rule.** The two platforms share the ARM CPU family and a GB10-family GPU, and nothing
above that. A title or probe that works on one and fails on the other shows that the failure is
not intrinsic to the title (or the question) on this GPU family. **It does not say which layer
on the failing side is at fault.** That takes that platform's own bisection.

## Probes: one question, every implementation

Expected answers come from the Intel SDM (or the probe's source header). **No x86 hardware was
measured**: "SDM" is what the manual requires, not a measurement. Prism is a dimension, not one
column: "Prism Default" is a mode, and the last column names the per-program setting that changes
the answer, where one does.

| Probe / question | SDM (expected) | FEX | Box64 | qemu-i386 | Prism Default | Prism, changed by |
|---|---|---|---|---|---|---|
| `x87tags.32`: FNSTENV tag word after pushes | `TAG3 03ff`, `TOP3 5`, `TAG7 0003` | — | — | — | all match | — |
| `x87top.32`: FINCSTP/FDECSTP keep the tags (fixed probe) | `3fff 3fff 3fff 0003` | — | — | — | all match | — |
| `a3store.32`: the instruction before a `mov %eax,moffs32` runs once | `ADD1 3801`, `INC1 1`, `SHR1 7` | — | — | — | all match | — |
| `x87prec.32`: 64-bit mantissa kept (P64L / D64E / D64H) | `8` / `3fc3` / `80000000` | — | — | — | **0 / 0 / 0** (64-bit approximation); 53-bit controls pass | *Disable floating point optimization*: all 7 match |
| `x87sw.32`: precision flag PE after an inexact op | `0x20` | — | — | — | **0** | *Disable floating point optimization*: `0x20` |
| `x87sw.32`: C1 after a rounded-up store (PUC1) | `0x200` (unconfirmed against silicon) | — | — | — | **0** | *Disable floating point optimization*: `0x200` |
| `x87sw.32`: condition codes, IE, ZE | `4000 0100 0 4500`, `1`, `4` | — | — | — | all match | — |
| `cpuid.32`: DE / PSE advertised | `1 / 1` (a policy question, not semantics) | — | — | — | **0 / 0** | — |
| x87 state through a VEH `EXCEPTION_CONTINUE_EXECUTION` (`x87ctx32` case F) | preserved: `CW 037f` | — | — | — | preserved | — |
| `CREATE_NEW` on an existing file, 32-bit (`namedobj32`) | `ERROR_FILE_EXISTS` (80) | — | — | — | 80 | — |
| 32-bit OpenGL: `SetPixelFormat` succeeds (`fmt32`) | succeeds | — | — | — | yes: 236/260, format 1 works; the 24 refused are bitmap-only, same in 64-bit | — |
| Inline hook of `d3d11`/`dxgi` exports from x64 (`arm64x-hook64`) | hooks and restores | — | — | — | hooks and restores | — |
| Self-modifying code, rewrite of the very next instruction, 64-bit (`prism-smc64` D) | NEW code runs | — | — | — | **OLD** (3 runs) | *Strict self-modifying code support*, or the Strict / Very strict presets: NEW |
| Same, 32-bit (`prism-smc32` D) | NEW | — | — | — | NEW | — |
| x86-TSO message-passing litmus, 4 store kinds (`prism-memorder`) | 0 violations | — | — | — | 0 / 2,097,152 per kind, 32- and 64-bit | — |

Prism sources: [`rtx/PRISM.md`](rtx/PRISM.md) and
[`../evidence/2026-12-01-rtx-spark-day1/`](../evidence/2026-12-01-rtx-spark-day1/) (Windows 11
26H1 build 28000.3620). The probes are built by `tools/build-rtx-spark-kit.sh`; the Prism-specific
ones come from the Windows-on-ARM-Tools submodule.

## Titles tested on both

| Title | DGX Spark | RTX Spark | What the pair shows |
|---|---|---|---|

*None yet. The RTX test plan in [`rtx/RESULTS.md`](rtx/RESULTS.md#test-plan) starts with titles
whose DGX status is a known failure (Quake 4, RDR2, Elden Ring), so the first rows will be
controls for open DGX diagnoses.*

Per-platform results: [`dgx/RESULTS.md`](dgx/RESULTS.md), [`rtx/RESULTS.md`](rtx/RESULTS.md).
