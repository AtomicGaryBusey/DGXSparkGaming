# RTX Spark: what the probes found about Prism

Measured 2026-12-01 on one RTX Spark: Windows 11 Pro 26H1 build 28000.3620, 64/64 split, on AC.
Probes only, no games. The full write-up, with its limits, is
[`../../notes/2026-12-01-rtx-spark-day1.md`](../../notes/2026-12-01-rtx-spark-day1.md); the raw
outputs and binary hashes are in [`../../evidence/2026-12-01-rtx-spark-day1/`](../../evidence/2026-12-01-rtx-spark-day1/).
Every probe's expected answer comes from the Intel SDM or its own source header, never from
whichever implementation ran first. **No x86 hardware was measured.**

## At Prism's default settings

| Question | Prism, Default | DGX Spark (for contrast) |
|---|---|---|
| 32-bit OpenGL pixel formats (the id Tech 4 precondition) | **Work**, from NVIDIA's own driver (`4.6.0 NVIDIA 621.47`). 236/260; the 24 refused are Windows' bitmap-only formats, same in 64-bit | FEX-32 0/320, Box64-32 320/320 |
| x87 tag word, FINCSTP/FDECSTP | Correct | FEX correct, Box64 wrong |
| `a3` store with `.data` | Correct | FEX bug |
| x87 state through a VEH `EXCEPTION_CONTINUE_EXECUTION` | Preserved | FEX zeroes it |
| `CREATE_NEW` on an existing file | `ERROR_FILE_EXISTS` (80), correct | Box64 returns 998 |
| x87 precision | **64-bit approximation** (as Microsoft documents) | FEX and qemu exact; Box64 doubles |
| x87 status flags | Condition codes and ZE correct; **PE not set**; C1 after a rounded-up store = 0 | FEX keeps IE only; Box64 none |
| CPUID DE/PSE | Not advertised (policy, not a bug) | FEX 2611 advertises them |
| 32-bit vs 64-bit CPU | 32-bit sees "Virtual CPU", no AVX; 64-bit sees "AuthenticAMD" with AVX2 | — |
| Inline-hooking `d3d11`/`dxgi` exports from **x64** | **Works and restores.** Exports are ARM64X fast-forward stubs that jump into ARM64EC code in the same DLL | Works under FEX |
| Inline-hooking a `d3d11`/`dxgi` **COM method** from x64 (the address read from an object's vtable) | **Crashes: `EXCEPTION_ILLEGAL_INSTRUCTION`** on the first call. Vtable slots skip the fast-forward stub and point straight at ARM64EC code, so an x64 hooking library (Detours) writes an x64 `jmp` over native ARM64 instructions. Swapping the vtable slot instead works. Found in Community Shaders 2.0.1 (Skyrim SE), fixed by a 31-line patch: [`../../evidence/2026-12-02-skyrimse-cs-arm64ec-crash/`](../../evidence/2026-12-02-skyrimse-cs-arm64ec-crash/) | not applicable (no ARM64X DLLs under Wine) |
| Self-modifying code, rewrite of the very next instruction | **64-bit runs the OLD code; 32-bit runs the new** (three runs). The SDM requires the new. **Same on a Snapdragon 8cx Gen 3** (ThinkPad X13s, Prism 26100.9756), so it is Prism, not this machine | Wine+FEX and Wine+Box64: NEW in every case ([`../COMPARISON.md`](../COMPARISON.md)). The gap is Prism's |
| x86 store ordering (message-passing litmus test; plain, SSE, x87, string stores) | **0 violations** in 2,097,152 per kind, 32- and 64-bit | Wine+FEX: 0. Wine+Box64: violations in every kind at its default and at `BOX64_DYNAREC_STRONGMEM=1` and `=3`; 0 at `=4`, its documented TSO mode ([`../../notes/upstream/box64-issue-5-tso-message-passing.md`](../../notes/upstream/box64-issue-5-tso-message-passing.md)) ([`../COMPARISON.md`](../COMPARISON.md)) |
| Hybrid system DLLs | 32-bit `ntdll`/`kernel32`/`kernelbase` are CHPE (hybrid); `user32` plain x86 | — |

## What each per-program setting changes

All 15 registry names are mapped to the dialog's options, one-to-one, by driving the real dialog.
10 have a measured effect. Per-flag table and data:
[`../../evidence/2026-12-01-rtx-spark-day1/flag-matrix/README.md`](../../evidence/2026-12-01-rtx-spark-day1/flag-matrix/README.md).

| Dialog option (flag) | Measured effect |
|---|---|
| Disable floating point optimization (`ARM64ENABLESTRONGFLOAT`) | x87 becomes 80-bit; precision **and** all status flags match the SDM, including C1 = 1 after a rounded-up store, which FEX, Box64, qemu and Prism's own default all get wrong |
| Show newer emulated CPU features (`ARM64SHOWAVX`, x86) | 32-bit sees XSAVE/OSXSAVE/AVX/AVX2 |
| Hide newer emulated CPU features (`ARM64HIDEAVX`, x64) | 64-bit loses AVX, AVX2, FMA, F16C, XSAVE, MOVBE, RDRAND, BMI1/2, LZCNT |
| Hide x64 emulation capability (`ARM64FORCEX86ONLY`, x86) | CPUID loses long mode; `GetNativeSystemInfo` reports x86 |
| Disable hybrid execution mode (`ARM64CHPEDISABLED`, x86) | system DLLs load as plain x86 instead of CHPE |
| Strict self-modifying code support (`ARM64INTERNALSELFMODRESTRICTED`) | **fixes the 64-bit stale-code case** |
| Force single-core operation (`ARM64SINGLECORESPECIFIC`) | all threads on one CPU; the APIs still report 20 |
| Preset Safe / Strict / Very strict | Safe = hybrid off; Strict and Very strict = hybrid off + strict SMC |
| Disable application cache, Disable RWX page optimization, Additional lightweight protections, Strict and Very strict multi-core | no effect seen by these probes (not the same as "does nothing") |

## What this means for games (hypotheses, to be tested per title)

- **Old x87-heavy games** (id Tech 4 and its era): try *Disable floating point optimization*.
  **No preset turns it on**, not even Very strict.
- **Games, DRM or scripting engines that patch code in place**, in a 64-bit exe: try *Strict
  self-modifying code support* if they misbehave at Default.
- **Injection tools (ReShade, OptiScaler, SKSE graphics plugins)**: inline-hooking an export works
  from x64; inline-hooking a COM method read from a vtable does **not** (it overwrites ARM64EC
  code). A tool that does the second crashes at its first D3D call with
  `EXCEPTION_ILLEGAL_INSTRUCTION` at a `jmp` inside `d3d11.dll` or `dxgi.dll`. That signature
  points to the hook, not to the game. Whether a given tool runs is still a game test.
- **32-bit OpenGL titles** have their precondition met: the NVIDIA driver serves them.

None of these is a game result yet. Each becomes one only through [`RESULTS.md`](RESULTS.md).
