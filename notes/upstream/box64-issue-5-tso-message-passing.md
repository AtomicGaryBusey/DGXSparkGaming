# Box64 and x86-TSO message passing — STATUS: NOT A BUG, NOT FILED (documented behaviour)

> **Outcome (2026-12-01).** Under Wine, Box64 0.4.4 broke x86 store ordering at
> `BOX64_DYNAREC_STRONGMEM` 0, 1 and 3. That looked like a bug until Box64's own documentation
> was read: levels 0–3 are documented as approximations ("in a limited way"), and level **4**
> is documented as "Mimic x86 TSO". A native ELF run at level 4 gave **0 violations** in every
> kind, bitness and fence mode. **Box64 works as documented, so there is nothing to file.** This
> file stays as the record of why, and of what each level does and does not guarantee.

**Versions:** Box64 v0.4.4 (`2f130fab1`) plus this project's two local patches (box32 libc
wrappers; FSAVE tag word), which do not touch the memory model; FEX-Emu 2611.1.
**Host:** NVIDIA GB10 (Grace-Blackwell), ARM64, 20 cores.

## The test

```
writer:  DATA[i] = 1  (store kind K);   FLAG[i] = 1   (plain mov)
reader:  while (FLAG[i] == 0) ;         r = DATA[i]   (plain loads, no fence, no lock)
x86-TSO forbids r == 0.
```

[`tools/probes/memorder/mp-litmus.c`](../../tools/probes/memorder/mp-litmus.c): a plain Linux
ELF (pthreads, no Wine). The store kinds are plain `mov`, `MOVUPS`, x87 `FSTP m64` and `REP STOSD`.
An argument adds an `MFENCE` on the writer side, the reader side or both. On x86 hardware each
fence is a no-op, but under a translator it shows which ordering was lost. objdump confirmed
that in mode `none` neither hot loop executes `MFENCE` or `LOCK`.

## Results, native ELF (no Wine)

Violations per kind, `mov / sse / x87 / string`, out of 2,097,152 each. Built with Ubuntu's x86
Linux cross gcc 13.3, `-O2 -pthread` (32-bit also `-msse2`). Raw outputs:
`evidence/2026-12-01-dgx-mp-litmus-native/`.

| runtime | none | writer MFENCE | reader MFENCE | both |
|---|---|---|---|---|
| Box64 64-bit, `STRONGMEM=0` (default) | 12 / 283 / 87 / 4,403 | 1,213 / 1,356 / 1,228 / 1,449 | 16 / 265 / 40 / 599 | 0 |
| Box64 64-bit, `STRONGMEM=3` | 748 / 908 / 529 / 631 | 47 / 22 / 15 / 30 | **0** | 0 |
| **Box64 64-bit, `STRONGMEM=4`** | **0** | 0 | 0 | 0 |
| **Box64 32-bit, `STRONGMEM=4`** | **0** | 0 | 0 | 0 |
| FEX 64-bit and 32-bit (control) | 0 | 0 | 0 | 0 |

## What each level means for software that relies on x86 ordering

- **`STRONGMEM=0` (default):** both sides lose ordering. Fences on both sides are needed to get 0.
- **`STRONGMEM=3`:** store order is kept, but the **reader's loads can still reorder**. A reader-side
  `MFENCE` alone clears it. This fits the documentation, which describes levels 1–3 as adding
  barriers when *writing*.
- **`STRONGMEM=4`:** 0 in every mode. Use it for code that publishes data between threads with
  plain stores and loads, at whatever performance cost it carries (not measured here).

Earlier Wine runs agree: violations at 0, 1 and 3, in every kind
(`evidence/2026-12-01-dgx-prism-probes-under-wine/`).

## What was got wrong on the way, kept so it is not repeated

The first reading, "TSO lost even at Box64's strongest setting", was written before anyone read
Box64's option documentation. Level 3 is not the strongest. **Before calling a translator's
behaviour a bug, read what the translator documents for that option**, and test the
documented strongest setting.

## Not re-checked

- v0.4.5 (the newest release at the time) was not available on the test machine, so its level 4 was not run.
- Performance at level 4 was not measured.
- No game failure has been attributed to any of this.
