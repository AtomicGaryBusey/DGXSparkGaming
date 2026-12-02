# DGX Spark side of the probe comparison (2026-12-01)

The FEX, Box64 and qemu-i386 answers to every `tools/isa-probe/` probe, measured on the same
day as the RTX Spark's Prism runs, for `docs/COMPARISON.md`. Freestanding 32-bit ELFs: no Wine,
no game, no GPU. Expected answers come from each probe's `.expect` file (the Intel SDM).

| File | What |
|---|---|
| `isa-probe-fex-box64.txt` | `tools/isa-probe.sh <probe>` for all six probes: FEX and Box64 side by side |
| `qemu-i386.txt` | the same `.S` sources built with the RootFS binutils, run under `qemu-i386` (TCG), as an independent third implementation |

## Versions (read from the machine, not from memory)

- **FEX** `fex-emu-armv8.4` / `fex-emu-wine` **2611.1**.
- **Box64 0.4.4, PATCHED**: `/usr/local/bin/box64` md5 `89cd9de8…` = this repo's
  `tools/build-box64-symfix.sh` build (four box32 libc wrappers + the FSAVE tag-word rotation fix),
  per `tools/box64-swap.sh status`. **Not stock.** Stock (`97aeb516…`) answers differently on
  `x87tags.32` (tag word written stack-relative, `0xffc0` for `0x03ff`): see
  `../2026-09-08-box64-x87-tagword/`. Swapping to stock needs sudo, so it was not re-run today.
- **qemu-i386 8.2.2** (TCG).

## What changed since the probes were written

- `a3store.32` and `cpuid.32` **pass under FEX 2611.1**. Both were FEX failures on 2607/2608
  (CLAUDE.md's `a3` signature, and CPUID DE/PSE = 0). One run on one build; the "no `.data` in a
  probe" rule stays.
- `x87tags.32` passes under **patched** Box64; `x87top.32` still fails there (FINCSTP/FDECSTP do
  not rotate the tag array: INC1 `0xfffc`, DEC1 `0xcfff`, IN7 `0x000c`). The FSAVE fix does not
  cover it.
