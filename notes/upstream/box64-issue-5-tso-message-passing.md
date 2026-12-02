# [DynaRec] Message-passing (MP) litmus: x86-TSO-forbidden outcome observed — STATUS: DRAFT, NOT READY

> **Do not file yet.** Box64 documents `BOX64_DYNAREC_STRONGMEM` 0–3 as approximations
> ("in a limited way") and level **4** as "Mimic x86 TSO". Everything measured so far is at 0, 1
> and 3, so it is **documented behaviour, not a defect**. This becomes a bug report only if the
> run plan below shows violations at `STRONGMEM=4`. The two possible outcomes, and what to file
> in each, are at the end.

**Repo:** ptitSeb/box64 · **Version:** v0.4.4 (`2f130fab1`), plus this project's two local
patches (box32 libc wrappers; FSAVE tag word), which do not touch the memory model.
**Host:** NVIDIA GB10 (Grace-Blackwell), ARM64, 20 cores · **Guest:** x86-64 and i386

## Summary (as it would be filed, if level 4 fails)

A two-thread message-passing test, which x86-TSO guarantees can never observe the old `DATA`
after the new `FLAG`, observes it under Box64 in every store kind tested (plain `mov`,
`MOVUPS`, x87 `FSTP m64`, `REP STOSD`). The same binary gives 0 violations under FEX-Emu.

## The test

```
writer:  DATA[i] = 1  (store kind K);   FLAG[i] = 1   (plain mov)
reader:  while (FLAG[i] == 0) ;         r = DATA[i]   (plain loads, no fence, no lock)
x86-TSO forbids r == 0.
```

Reproducer: [`tools/probes/memorder/mp-litmus.c`](../../tools/probes/memorder/mp-litmus.c),
a plain Linux ELF (pthreads, no Wine). Build with `gcc -O2 -pthread`, or `-m32 -msse2` for i386.
An argument adds an `MFENCE` on the writer side, the reader side or both. Each is a no-op on x86
hardware, so every mode must give 0. Under a translator, which fence removes the violations
shows which ordering was lost: store→store on the writer, or load→load on the reader.

## Measured so far (Windows PE under Wine — not yet reproduced without Wine)

`prism-memorder{32,64}.exe` (Windows-on-ARM-Tools v0.1.0, the same test as a Win32 PE), run as
`box64 <Proton Experimental wine> <exe>` on 2026-12-01. Violations out of 2,097,152 per kind:

| run | mov | sse | x87 | string |
|---|---|---|---|---|
| 64-bit, `STRONGMEM` unset (0) | 854 | 20,334 | 832 | 16,451 |
| 32-bit, unset (0) | 3,983 | 12,779 | 3,009 | 7,648 |
| 64-bit, `STRONGMEM=1` | 2,451 | 7,343 | 6,249 | 1,020 |
| 32-bit, `STRONGMEM=1` | 140 | 5,135 | 3,919 | 145 |
| 64-bit, `STRONGMEM=3` (logged as received by every process) | 867 | 550 | 241 | 229 |

**Control, same binary:** Wine + FEX-Emu 2611.1 = **0** in every kind and bitness; Microsoft
Prism (Windows 11 on Arm, default settings) = **0**. So the test can pass, and it can fail.
Raw outputs: `evidence/2026-12-01-dgx-prism-probes-under-wine/` in
<https://github.com/AtomicGaryBusey/DGXSparkGaming>.

## Run plan (decides whether this is filed)

The native ELF, under `box64` invoked explicitly. Record the banner and the Box64 version.

| | none | writer | reader | both |
|---|---|---|---|---|
| Box64, 64-bit, `STRONGMEM=0` | | | | |
| Box64, 64-bit, `STRONGMEM=3` | | | | |
| **Box64, 64-bit, `STRONGMEM=4`** | | | | |
| Box64, 32-bit, `STRONGMEM=4` | | | | |
| FEX, 64-bit (control: must be 0) | | | | |
| FEX, 32-bit (control: must be 0) | | | | |

Then repeat the `STRONGMEM=4` rows on the newest release (v0.4.5 at the time of writing), so the
report is not about a version upstream has already moved past.

## What to file, by outcome

- **`STRONGMEM=4` gives 0.** Box64 works as documented. Nothing to file as a bug. At most, a short
  note that levels 1–3 do not cover message passing (if the fence modes show the loss is on the
  **reader** side, that is consistent with levels documented as adding barriers when writing), so
  software that relies on MP needs level 4. Only file it if the maintainers would find it useful.
  This project then records: "Box64 needs `STRONGMEM=4` for TSO-dependent code".
- **`STRONGMEM=4` still violates.** File as a bug: "level 4 is documented to mimic x86 TSO, and an
  MP litmus observes the forbidden outcome." Include the table, the fence-mode row that removes
  it, and the FEX control.

## Scope, stated up front

- No game failure has been attributed to this. It is a probe result.
- The Wine numbers mix Wine's code with the test's; that is why the native ELF exists.
- Counts vary run to run. Compare zero with non-zero, not one count with another.
