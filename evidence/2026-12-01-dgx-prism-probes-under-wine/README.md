# The Prism probes under Wine on the DGX Spark (2026-12-01)

`prism-smc` and `prism-memorder` from Windows-on-ARM-Tools (v0.1.0; built by
`tools/build-rtx-spark-kit.sh`, hashes in `exe-sha256.txt`), run on the ZGX under **Proton
Experimental's Wine**, to see whether the RTX Spark's Prism result (64-bit "rewrite the very next
instruction" runs stale code at Default) is Prism-specific. Approved by AGB for after hours.

## FEX: measured

`run_pe.py fex <exe>` runs `FEXBash -c "wine <exe>"` (the kit-builder `SMOKE` route) and samples
`/proc/<pid>/exe` of every process naming the probe while it runs. Every run recorded
`runtime_actual = /usr/bin/FEX` and no Box64 banner (`*.run.json`). FEX 2611.1.

| Probe | Result |
|---|---|
| `prism-smc64` | **NEW in all five cases**, including D (same-block, cold and hot) |
| `prism-smc32` | NEW in all five cases |
| `prism-memorder32` / `64` | 0 violations in 2,097,152 iterations for each of mov / sse / x87 / string |
| `prism-env32` / `64` | 32-bit reports **195 CPUs**; see below |

So the 64-bit next-instruction case that Prism gets wrong at Default is **right under FEX**. Wine
is in this path and not in Prism's, so this says FEX + Wine handle it, not FEX alone.

**A 32-bit CPU-count defect under Wine+FEX** (observation, cause not attributed).
`prism-memorder32` reported `cpus=195`, so `prism-env32` / `prism-env64` were run the same way:

| | 32-bit process | 64-bit process |
|---|---|---|
| `GetSystemInfo().dwNumberOfProcessors` | **195** | 20 |
| `GetNativeSystemInfo().dwNumberOfProcessors` | **195** | 20 |
| `GetActiveProcessorCount` | 20 | 20 |
| system affinity mask, bits set | 32 (a 32-bit mask, full) | 20 |
| process affinity mask, bits set | 20 | 20 |
| distinct CPUs threads actually landed on | 19 of 64 threads | 19 of 40 threads |

The machine has 20 cores. Only the 32-bit (WOW64) `SYSTEM_INFO` count is wrong; the CPUs that
threads actually reach are real, so the memorder litmus result is unaffected. **Whether this is
Wine's WOW64 or FEX** cannot be said from one implementation: the Box64 control is blocked (below),
and Prism on the RTX Spark reports 20 for the same probe. A program that sizes a thread pool from
`GetSystemInfo` in a 32-bit process would ask for 195 threads here.
(`arch=9` in this output is `PROCESSOR_ARCHITECTURE_AMD64`, per `winnt.h`; ARM64 is 12.)

## Box64: NOT run, because binfmt no longer sends x86 programs to Box64

Both routes failed before the probe started, with
`x86_64-binfmt-P: Could not open '/lib64/ld-linux-x86-64.so.2'`. That is **QEMU's** binfmt
handler, not Box64's. `qemu-user-binfmt` was installed on **2026-09-27** (`apt install
qemu-user clang llvm`) and registers `qemu-x86_64` / `qemu-i386` after Box64's entries; the most
recently registered handler wins. Proof: a static x86 ELF run by path computes `x87prec` with
the full 64-bit mantissa (`P64L 0x8`) and prints no Box64 banner. Box64 gives `P64L 0` and a
banner; FEX is not registered at all. So that run was QEMU.

Consequences:
- Any x86 program run **by path** on this machine since 2026-09-27 ran under QEMU, or failed for
  lack of an x86 loader. Wine needs that loader, so a Wine/Proton run whose children go through
  binfmt cannot start under Box64 today.
- `tools/isa-probe.sh` is unaffected: it calls `box64` explicitly. So is everything else in
  `../2026-12-01-dgx-comparison-baseline/`.
- No game run is on record after 2026-09-09, so no published result measured QEMU while labelled
  Box64.
- `tools/run-both.sh --which` still printed "Box64": it did not know about QEMU's entries. It is
  fixed in the same commit series.
