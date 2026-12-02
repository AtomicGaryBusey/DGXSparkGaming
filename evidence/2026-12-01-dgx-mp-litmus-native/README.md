# x86-TSO message passing as a native Linux ELF: Box64 STRONGMEM levels, FEX control (2026-12-01)

Follow-up to `../2026-12-01-dgx-prism-probes-under-wine/`, where the Windows litmus under
Wine + Box64 saw TSO violations at `BOX64_DYNAREC_STRONGMEM` 0, 1 and 3. **Box64 documents level 4
as "Mimic x86 TSO similarly to QEMU's approach, for evaluation purposes"** (`docs/USAGE.md` in the
v0.4.4 source this build came from; levels 1–3 are documented as "limited"). That note had claimed
"even its strongest STRONGMEM level does not remove it". **That was wrong: level 4 was not tested.**
The RTX Spark session caught it and wrote this Wine-free reproducer, so the question could be settled.

**Result: at STRONGMEM=4, Box64 shows 0 violations in every case. Nothing to report upstream.**

## What ran

- Source: `tools/probes/memorder/mp-litmus.c` (RTX Spark session; git blob sha256 `a6ea3cc0…`).
- Built with Ubuntu's x86 Linux cross gcc 13.3 (`tools/setup-x86-linux-cross.sh`, new today):
  `x86-64-gcc -O2 -pthread` and `i686-gcc -O2 -msse2 -pthread`, `-Wall -Wextra` clean.
  Hashes: `binaries-sha256.txt`.
- `writer{32,64}.dis.txt`, `reader{32,64}.dis.txt`: the hot loops. In mode `none` neither executes
  an `mfence` or a `lock`; the single `mfence` in each function is behind the `wfence` / `rfence`
  branch.
- Box64 0.4.4, this repo's patched build (md5 `89cd9de8…`; the patches do not touch the memory
  model), invoked explicitly as `box64 ./mp-litmusNN <mode>` with `BOX64_LOG=1`. Each run's log
  confirms the `STRONGMEM` value it received (`runs/*.box64-log.txt`). FEX 2611.1 as `FEX ./mp-litmusNN`.
- Each cell is violations out of 2,097,152 (262,144 × 8 rounds), writer and reader pinned to CPUs 2 and 3.

## Results (mov / sse / x87 / string)

| Runtime | `none` | `writer` (MFENCE between stores) | `reader` (MFENCE between loads) | `both` |
|---|---|---|---|---|
| Box64 64-bit, STRONGMEM=0 | 12 / 283 / 87 / 4403 | 1213 / 1356 / 1228 / 1449 | 16 / 265 / 40 / 599 | 0 |
| Box64 64-bit, STRONGMEM=3 | 748 / 908 / 529 / 631 | 47 / 22 / 15 / 30 | **0** | 0 |
| **Box64 64-bit, STRONGMEM=4** | **0** | **0** | **0** | **0** |
| **Box64 32-bit, STRONGMEM=4** | **0** | **0** | **0** | **0** |
| FEX 64-bit | 0 | 0 | 0 | 0 |
| FEX 32-bit | 0 | 0 | 0 | 0 |

## Reading

- **Level 4 delivers what it documents.** The Wine-run violations at 0/1/3 are Box64's documented
  "limited" emulation, not a defect.
- **Level 3 keeps store order but not load order.** A reader-side MFENCE alone clears it, a
  writer-side one does not. That is the test's own diagnostic (see its header): the residue at
  level 3 is load→load reordering in the reader.
- **Level 0 loses both.** Neither single fence clears it; only both do.
- FEX keeps TSO for this pattern in every mode, at its default configuration (`TSOEnabled=1`).
- Not done: re-running the level-4 rows on Box64 0.4.5 (no such build here).
