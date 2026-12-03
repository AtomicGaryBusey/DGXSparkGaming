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
| `x87tags.32`: FNSTENV tag word after pushes | `TAG3 03ff`, `TOP3 5`, `TAG7 0003` | all match | patched: all match. **Stock: `TAG3 ffc0`** (written stack-relative)ᵇ | all match | all match | — |
| `x87top.32`: FINCSTP/FDECSTP keep the tags (fixed probe) | `3fff 3fff 3fff 0003` | all match | **`INC1 fffc`, `DEC1 cfff`, `IN7 000c`** (tags not rotated); `RT1` matches | all match | all match | — |
| `a3store.32`: the instruction before a `mov %eax,moffs32` runs once | `ADD1 3801`, `INC1 1`, `SHR1 7` | 2611.1: all match (2607/2608: the preceding op ran twice)ᶜ | all match | all match | all match | — |
| `x87prec.32`: 64-bit mantissa kept (P64L / D64E / D64H) | `8` / `3fc3` / `80000000` | all 7 match | **0 / 0 / 0** (computes in doubles); 53-bit controls pass | all 7 match | **0 / 0 / 0** (64-bit approximation); 53-bit controls pass | *Disable floating point optimization*: all 7 match |
| `x87sw.32`: precision flag PE after an inexact op | `0x20` | **0** | **0** | `0x20` | **0** | *Disable floating point optimization*: `0x20` |
| `x87sw.32`: C1 after a rounded-up store (PUC1) | `0x200` (unconfirmed against silicon) | **0** | **0** | **0** | **0** | *Disable floating point optimization*: `0x200` |
| `x87sw.32`: condition codes, IE, ZE | `4000 0100 0 4500`, `1`, `4` | codes match; IE `1`; **ZE 0** | codes match; **IE 0, ZE 0** | all match | all match | — |
| `cpuid.32`: DE / PSE advertised | `1 / 1` (a policy question, not semantics) | 2611.1: `1 / 1` (2607/2608: `0 / 0`) | `1 / 1` | `1 / 1` | **0 / 0** | — |
| x87 state through a VEH `EXCEPTION_CONTINUE_EXECUTION` (`x87ctx32` case F) | preserved: `CW 037f` | **zeroed: `CW 0000`, `TW ffff`, `TOP 0`** (FEX 2607/2608, under Proton Wine)ᵈ | stock: **`SW 00ff`, `TW 0000`**, `CW 037f` (under Proton Wine)ᵈ | n/a (needs Win32) | preserved | — |
| `CREATE_NEW` on an existing file, 32-bit (`namedobj32`) | `ERROR_FILE_EXISTS` (80) | 80 | **998 `ERROR_NOACCESS`**, stock and patchedᵉ | n/a (needs Win32) | 80 | — |
| 32-bit OpenGL: `SetPixelFormat` succeeds (`fmt32`) | succeeds | **no**: `SetPixelFormat` fails on format 1 and on the chosen format, `GetLastError` 0 (320 formats offered)ᶠ | yes: format 1 and the chosen format; `GL_VERSION 4.6.0 NVIDIA 580.173.02`ᶠ | n/a | yes: 236/260, format 1 works; the 24 refused are bitmap-only, same in 64-bit | — |
| Inline hook of `d3d11`/`dxgi` exports from x64 (`arm64x-hook64`) | hooks and restores | n/a (Windows' ARM64X DLLs; Wine's d3d11 is a different question) | n/a | n/a | hooks and restores | — |
| Self-modifying code, rewrite of the very next instruction, 64-bit (`prism-smc64` D) | NEW code runs | **NEW**, all 5 cases (under Proton Wine)ᵍ | **NEW**, all 5 cases (under Proton Wine)ʰ | n/a (needs Win32) | **OLD** (3 runs) | *Strict self-modifying code support*, or the Strict / Very strict presets: NEW |
| Same, 32-bit (`prism-smc32` D) | NEW | NEW, all 5 cases (under Proton Wine)ᵍ | NEW, all 5 cases (under Proton Wine)ʰ | n/a (needs Win32) | NEW | — |
| x86-TSO message-passing litmus, 4 store kinds (`prism-memorder`) | 0 violations | 0 / 2,097,152 per kind, 32- and 64-bit (under Proton Wine)ᵍ | **violations in every kind**, 32- and 64-bit: e.g. 64-bit mov 854, sse 20,334 of 2,097,152; still present with `BOX64_DYNAREC_STRONGMEM=1` and `=3` (under Proton Wine)ʰ; **0 at `STRONGMEM=4`** ("mimic x86 TSO", native ELF)ⁱ | n/a (needs Win32) | 0 / 2,097,152 per kind, 32- and 64-bit | — |

DGX sources (FEX / Box64 / qemu-i386):
- Cells without a footnote mark: [`../evidence/2026-12-01-dgx-comparison-baseline/`](../evidence/2026-12-01-dgx-comparison-baseline/),
  measured 2026-12-01 with **FEX 2611.1**, **Box64 0.4.4 as installed here, which is this repo's
  patched build** (md5 `89cd9de8…`, not stock), and **qemu-i386 8.2.2** (TCG). Freestanding ELFs, no
  Wine.
- ᵇ Stock Box64: [`../evidence/2026-09-08-box64-x87-tagword/`](../evidence/2026-09-08-box64-x87-tagword/).
- ᶜ FEX 2607/2608 `a3` store: [`../notes/upstream/fex-issue-1-a3-store-duplicates-preceding-op.md`](../notes/upstream/fex-issue-1-a3-store-duplicates-preceding-op.md).
- ᵈ [`../evidence/2026-09-07-quake4-x87/probe-windows-pe-fex-vs-box64.txt`](../evidence/2026-09-07-quake4-x87/probe-windows-pe-fex-vs-box64.txt)
  (2026-09-07: FEX 2607/2608 and stock Box64, both under Proton Wine). **Not re-run on today's
  versions**, and Wine is in the path, so this is not a pure translator answer.
- ᵉ [`../notes/box64-bug-3-ntcreatefile-collision.md`](../notes/box64-bug-3-ntcreatefile-collision.md).
- ᶠ [`../evidence/2026-09-08-setpixelformat-fex/`](../evidence/2026-09-08-setpixelformat-fex/): the
  single-format probe under both translators, Proton Wine, driver 580.173.02. The full 320-format
  sweep (FEX 0/320, Box64 320/320) is quoted in `CLAUDE.md` but its output was never committed, so
  the counts are left out here.
- ᵍ [`../evidence/2026-12-01-dgx-prism-probes-under-wine/`](../evidence/2026-12-01-dgx-prism-probes-under-wine/):
  FEX 2611.1 under Proton Experimental's Wine, `runtime_actual` `/usr/bin/FEX` on every run. Wine is
  in this path and not in Prism's, so a NEW here is "FEX + Wine".
- ʰ Same folder: Box64 0.4.4 (this repo's patched build; the patches do not touch the memory model)
  under Proton Experimental's Wine. These were measured after QEMU's x86 binfmt entries, which had
  taken x86 over on 2026-09-27, were masked on 2026-12-01. The litmus is sound: the same binary
  gives 0 under FEX and Prism, and the reader and writer were disassembled.
- ⁱ [`../evidence/2026-12-01-dgx-mp-litmus-native/`](../evidence/2026-12-01-dgx-mp-litmus-native/):
  the same test as a plain Linux ELF (`tools/probes/memorder/mp-litmus.c`). Box64 documents levels
  1–3 as "limited" and level 4 as x86-TSO; level 4 gives 0 violations, 32- and 64-bit, in every
  fence mode. So the Wine-run violations are documented behaviour of the default, not a defect.
- "not run": the probe has not been run on the DGX side. It is a Win32 PE, so it would run under
  Wine as well as the translator.

Prism sources: [`rtx/PRISM.md`](rtx/PRISM.md) and
[`../evidence/2026-12-01-rtx-spark-day1/`](../evidence/2026-12-01-rtx-spark-day1/) (Windows 11
26H1 build 28000.3620). The probes are built by `tools/build-rtx-spark-kit.sh`; the Prism-specific
ones come from the Windows-on-ARM-Tools submodule.

## Titles tested on both

| Title | DGX Spark | RTX Spark | What the pair shows |
|---|---|---|---|
| **Quake 4** (32-bit OpenGL, id Tech 4) | **Depends on the translator.** Box64: plays (`game/airdefense1`, movement and weapons, human at the keyboard, 2026-09-07; the run did not record whether the local Box64 patches were in). FEX: `SetPixelFormat failed`, no GL context, so the x87 check is never reached. The one frame-1 x87 stop on record (`TAGS=0000ffc0`) cannot be attributed to a translator: its log was overwritten. [`dgx/RESULTS.md`](dgx/RESULTS.md) | Prism Default: plays, about 60 fps, and the engine's x87 check never fired in about 5 minutes. [`rtx/RESULTS.md`](rtx/RESULTS.md) | The game plays on both platforms, so nothing about it is intrinsic to the title on this GPU family. On the DGX the translator decides: FEX stops at WGL pixel-format selection, before the engine's x87 check can run. The x87 check has not fired in any run whose translator is known, on either platform |

Per-platform results: [`dgx/RESULTS.md`](dgx/RESULTS.md), [`rtx/RESULTS.md`](rtx/RESULTS.md).
