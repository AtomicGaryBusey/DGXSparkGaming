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

**A 32-bit CPU-count defect under Wine+FEX** (attributed to FEX below, by the Box64 control).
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
threads actually reach are real, so the memorder litmus result is unaffected. Wine's WOW64 or FEX?
The Box64 control below answers it: **FEX**. Prism on the RTX Spark also reports 20. A program that sizes a thread pool from
`GetSystemInfo` in a 32-bit process would ask for 195 threads here.
(`arch=9` in this output is `PROCESSOR_ARCHITECTURE_AMD64`, per `winnt.h`; ARM64 is 12.)

## Box64: measured, after binfmt was fixed (same evening)

**What had been blocking it.** On the first attempt both routes failed before the probe
started, with `x86_64-binfmt-P: Could not open '/lib64/ld-linux-x86-64.so.2'`. That is
**QEMU's** binfmt handler. `qemu-user-binfmt` came in on **2026-09-27** (`apt install qemu-user
clang llvm`) and registers `qemu-x86_64` / `qemu-i386` after Box64's entries; the most recently
registered handler wins. Measured: an x86 ELF run by path had `/proc/<pid>/exe` =
`/usr/bin/qemu-x86_64` (`qemu-i386` for 32-bit). So from 2026-09-27 every x86 program run by path
on this machine ran under QEMU, and Wine could not start under Box64. `tools/isa-probe.sh` was
unaffected (it calls `box64` explicitly), and no game run is on record after 2026-09-09.

**The fix (AGB, 2026-12-01).** This system registers binfmt through systemd's `binfmt.d`, not
`binfmt-support`, so `update-binfmts` does not exist here (an earlier version of this note and of
`CLAUDE.md` said to use it). What was run:

```
sudo ln -s /dev/null /etc/binfmt.d/qemu-x86_64.conf     # mask: survives reboots and upgrades
sudo ln -s /dev/null /etc/binfmt.d/qemu-i386.conf
sudo sh -c 'echo 0 > /proc/sys/fs/binfmt_misc/qemu-x86_64; echo 0 > /proc/sys/fs/binfmt_misc/qemu-i386'
```

Undo: remove the two links, then `sudo systemctl restart systemd-binfmt`. After the fix,
`binfmt-after-fix.txt`: both bitnesses measure `/usr/local/bin/box64`.

**The runs.** `run_pe.py box64 <exe>` runs `box64 <Proton Experimental wine> <exe>`; Wine's
children now go through binfmt to Box64 too. Box64 0.4.4 as installed is this repo's **patched**
build (md5 `89cd9de8…`); its two patches (box32 libc wrappers, FSAVE tag word) do not touch the
memory model. 64-bit runs record `runtime_actual = /usr/local/bin/box64`. For 32-bit runs box32
rewrites the command line, so the sampler could not match the probe; the proof there is the
`[BOX32]` banner on stderr (`*.banner.txt`).

| Probe | Box64 + Wine |
|---|---|
| `prism-smc64` | **NEW in all five cases**, including D cold and hot |
| `prism-smc32` | NEW in all five cases |
| `prism-memorder64`, default | **x86-TSO violations in every kind**: mov 854, sse 20,334, x87 832, string 16,451 (of 2,097,152 each) |
| `prism-memorder32`, default | mov 3,983, sse 12,779, x87 3,009, string 7,648 |
| `prism-memorder64`, `BOX64_DYNAREC_STRONGMEM=1` | still: 2,451 / 7,343 / 6,249 / 1,020 |
| `prism-memorder32`, `BOX64_DYNAREC_STRONGMEM=1` | still: 140 / 5,135 / 3,919 / 145 |
| `prism-memorder64`, `BOX64_DYNAREC_STRONGMEM=3` | still: 867 / 550 / 241 / 229. Box64 logged the setting as received in every process (`box64-strongmem3-received.txt`) |
| `prism-env32` | **20 CPUs** everywhere (`GetSystemInfo` 20, active 20, threads on 20 distinct CPUs) |
| `prism-env64` | 20 |

**Is the litmus sound?** The reader was disassembled: it spins on `FLAG` with a plain load, then
does a plain load of `DATA`, with no fence and no `lock`. `DATA == 0` after `FLAG == 1` is the
outcome x86-TSO forbids. The writer was checked earlier: plain stores, no fences. The **same
binary** gives **0 violations under FEX + Wine and under Prism**. So the probe discriminates.
Box64 0.4.4 loses store ordering on this message-passing pattern at `STRONGMEM` 0, 1 and 3.

> **⚠️ CORRECTION (same day).** This paragraph first said "its strongest `STRONGMEM` level does not
> remove it". **Wrong:** Box64 documents a level **4**, "Mimic x86 TSO", which was not tested here,
> and levels 1–3 are documented as "limited". The RTX Spark session caught it. Re-tested as a
> native ELF (`../2026-12-01-dgx-mp-litmus-native/`): **at STRONGMEM=4 Box64 gives 0 violations in
> every case**, so these Wine-run violations are documented behaviour, not a bug. The same run
> measured what was only guessed here: level 3 keeps store order but lets the reader's loads reorder.

## The 32-bit CPU count: FEX, not Wine

Same Wine build, same probe: **195** under FEX, **20** under Box64. The 32-bit `SYSTEM_INFO`
processor count is therefore wrong in FEX's 32-bit path, not in Wine. Still to do before an
upstream report: a minimal reproducer without Wine (a 32-bit ELF calling `sched_getaffinity` /
reading `/sys/devices/system/cpu/online` under FEX), to find which call returns the 195.
