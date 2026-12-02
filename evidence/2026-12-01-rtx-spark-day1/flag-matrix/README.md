# Prism flag-effect matrix (2026-12-01)

Each run is `tools/win/Measure-PrismFlagEffects.ps1` (its path on 2026-12-01; now
`tools/Windows-on-ARM-Tools/prism-flags/Measure-PrismFlagEffects.ps1`): every probe x every one of the 15 Prism
per-exe flags. Each copy carries exactly ONE flag, set and read back by `Set-PrismFlags.ps1`.
The baseline runs three times, each in its own folder. A line that varies between baselines is
masked as noise; so is the known noise listed in the script header (paths, 64-bit addresses,
handle numbers, the APIC id).

Both runs had their positive controls FIRE: `ARM64ENABLESTRONGFLOAT` changes `x87prec.32`, and
`ARM64SHOWAVX` changes `cpuidprobe32`. 0 registry values were left afterwards.

| File | Probes | Rows |
|---|---|---|
| `run-a-existing-probes.tsv` | kit 2: cpuidprobe32/64, x87prec, x87sw, x87tags, x87top, a3store, cpuid.32, x87ctx32, namedobj32; plus arm64x-hook64 v2 | every stable line a flag changed |
| `run-b-new-probes.tsv`, `run-b-summary.txt` | x87prec, cpuidprobe32 (controls); prism-env32/64, prism-smc32/64, prism-memorder32/64 | same |

The default-mode output of the new probes is in `../kit3-prism-probes/`.

## What each flag measurably changes (Windows 11 26H1 build 28000.3620)

| Flag (dialog option) | Measured effect | Run |
|---|---|---|
| `ARM64ENABLESTRONGFLOAT` (Disable floating point optimization) | x87 80-bit precision; x87sw status flags all SDM-exact | a, b |
| `ARM64SHOWAVX` (Show newer emulated CPU features, x86) | 32-bit CPUID: XSAVE/OSXSAVE/AVX/AVX2 = 1 | a, b |
| `ARM64HIDEAVX` (Hide newer emulated CPU features, x64) | 64-bit CPUID: AVX, AVX2, FMA, F16C, XSAVE/OSXSAVE, MOVBE, RDRAND, BMI1/2, LZCNT = 0 | a |
| `ARM64FORCEX86ONLY` (Hide x64 emulation capability) | 32-bit CPUID `8000_0001`: LM, SYSCALL, LAHF64 = 0; `GetNativeSystemInfo` arch 9 (AMD64) -> 0 (x86): the x86 app is told the host is not x64 | a, b |
| `ARM64CHPEDISABLED` (Disable hybrid execution mode) | 32-bit ntdll/kernel32/kernelbase load as plain x86 (no CHPE metadata) instead of hybrid | b |
| `ARM64SINGLECORESPECIFIC` (Force single-core) | 40 threads land on 1 CPU instead of 20. The APIs and affinity still report 20, so this pins the process rather than hiding cores | b |
| `ARM64INTERNALSELFMODRESTRICTED` (Strict self-modifying code support) | 64-bit same-block SMC: OLD (stale) -> NEW, cold and hot | b |
| `ARM64SAFEEMULATION` (preset Safe) | = CHPEDISABLED on these probes | b |
| `ARM64STRICTEXECUTION` (preset Strict) | = CHPEDISABLED + INTERNALSELFMODRESTRICTED on these probes | b |
| `ARM64VERYSTRICTEXECUTION` (preset Very strict) | same as Strict on these probes | b |
| `ARM64FASTSELFMODDISABLED` (Disable RWX page performance optimization) | none seen. The RWX cross-patch case is already NEW at Default | a, b |
| `ARM64BARRIERSX87_SIMD_ATOMIC`, `ARM64BARRIERSSTRINGSTORES` (multi-core Strict / Very strict) | none seen. The MP litmus shows 0 TSO violations even at Default ("Fast"), so there is nothing to tighten. The test can fail: the same binary under Wine+Box64 0.4.4 at its default setting violates TSO in every store kind (0 at `BOX64_DYNAREC_STRONGMEM=4`, its documented TSO mode) (`evidence/2026-12-01-dgx-prism-probes-under-wine/`), so 0 here is a real negative | a, b |
| `ARM64MISCLIGHTWEIGHTFIXES` (Additional lightweight emulation protections) | none seen. It changes how volatile metadata is treated; these mingw-built probes have none | a, b |
| `ARM64JITCACHEDISABLED` (Disable application cache) | none seen in any probe answer, as expected. Tested separately by `Test-PrismAppCache.ps1` (needs admin); first run gave no verdict (dead control) | a, b |

**None of the presets enables 80-bit x87.** x87prec is unchanged under Safe, Strict and Very strict
(runs a and b). For old x87-heavy games, `ARM64ENABLESTRONGFLOAT` has to be set on its own.

**Default-mode finding:** a 64-bit process that stores into the immediate of the very next
instruction and falls through to it runs the OLD code (prism-smc64 case D, three independent
runs). The 32-bit build of the same probe runs NEW. The Intel manual requires NEW (no x86 hardware was measured here). The patched
instruction is directly adjacent in both builds (encodings checked on the ZGX). Strict
self-modifying-code support, or the Strict/Very strict presets, fixes it.
Not reproduced under Wine+FEX 2611.1 or Wine+Box64 0.4.4 on the DGX Spark: both run NEW in every case (`evidence/2026-12-01-dgx-prism-probes-under-wine/`). Among the three implementations measured, the gap is Prism's.

"None seen" means these probes did not see one. It does not mean the flag does nothing.
