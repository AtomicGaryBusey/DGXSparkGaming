# RTX Spark, day one: what Prism does with the questions FEX and Box64 got wrong

> Provenance: measured 2026-12-01 on the Surface Laptop Ultra, by the RTX Spark agent session
> working with the ZGX session. Every number below is in `evidence/2026-12-01-rtx-spark-day1/`,
> which also lists the exact binaries (sha256) and conditions. The plan these results test is
> `notes/2026-11-12-rtx-spark-transfer-research.md`. **No game was run.** These are probe results.

## The rule for reading this note

A probe passing on RTX Spark shows that the question has a correct answer **on this GPU family
under one x86 implementation**. It does **not** say which DGX layer (FEX, Box64, Wine, Proton, the
Linux driver) is at fault for a DGX failure. That still needs the DGX-side bisection. The two
machines share the ARM CPU family and a GB10-family GPU, but nothing above that: Windows 11 and
Prism here; DGX OS, Wine/Proton and FEX/Box64 there.

## The machine

Measured, not taken from reviews. These are *variables* on RTX Spark, so they go with every result.

- GPU PCI ID `10DE:2E03` (SUBSYS `01091414`), named "RTX Spark N1X (6144-core …)". This settles
  the transfer note's 2E03-vs-2E06 / 6144-vs-5120 question **for this unit**.
- Driver 32.0.16.2147, newer than the 1742 build reviewed. OpenGL reports `4.6.0 NVIDIA 621.47`.
- Windows 11 Pro 26H1, build 28000.3620, ARM64.
- 20 cores, no SMT.
- 128 GB installed, **split 64/64, measured**: Windows sees 63.98 GB; the GPU reports 64,000 MiB
  (`nvidia-smi`, and the display driver's `qwMemorySize`). This was inferred at first and
  measured later the same day.
- Balanced power plan, on AC.

Full table: `docs/SPARK-PLATFORM.md`, RTX Spark section.

## Results

| Question | Prism, Default | Prism, the relevant setting | DGX Spark |
|---|---|---|---|
| 32-bit OpenGL: can a window get a pixel format? (`wglpf32`, `fmt32`) | **Yes**, through the **NVIDIA** ICD (`GL_VERSION 4.6.0 NVIDIA 621.47`), not Microsoft's GL-on-D3D12 pack. 236 of 260 formats; format 1 works | — | FEX-32 0/320, Box64-32 320/320 |
| …which 24 are refused? (`fmt32/64 -v`) | Formats 237–260, all `dwFlags=0x78` = `GENERIC_FORMAT\|SUPPORT_GDI\|DRAW_TO_BITMAP`, not draw-to-window. **Identical in 32- and 64-bit**: Windows' generic bitmap-only formats, refused for a window by design | — | — |
| x87 tag word (`x87tags`) | Correct | Correct (`fp80`) | FEX correct, Box64 wrong |
| FINCSTP/FDECSTP tag rotation (`x87top`) | Correct, 4/4. Kit 1's "mismatch" was a probe defect (below) | Correct | FEX correct, Box64 wrong |
| `a3` store with `.data` (`a3store`) | Correct | Correct | FEX bug |
| x87 state across a VEH `EXCEPTION_CONTINUE_EXECUTION` (`x87ctx32` case F) | **Preserved**: CW `037f`, TW `03ff`, TOP 5. All 8 cases OK | — | FEX zeroes it (CW `0000`) |
| `CreateFile CREATE_NEW` on an existing file (`namedobj32`) | `ERROR_FILE_EXISTS` (80), correct. Named kernel objects 183 | — | Box64 returns 998 |
| x87 80-bit precision (`x87prec`) | **64-bit approximation**: `P64L`, `D64E`, `D64H` = 0, 53-bit controls pass. As Microsoft documents | **SDM-exact on all 7** with `ARM64ENABLESTRONGFLOAT` | FEX and qemu exact; Box64 computes in doubles |
| x87 status flags (`x87sw`) | Condition codes correct. `ZE` correct, `PE` **not set**, `C1`-round-up 0 | **All 9 match the SDM**, including `PE` `0x20` and `C1` `0x200` | FEX keeps only `IE`; Box64 none; all three DGX-side implementations give C1 0 |
| CPUID leaf-1 DE/PSE (`cpuid`) | Not advertised (a policy choice, not a semantics bug) | Same under `fp80` | FEX 2611 advertises them |
| 32-bit AVX (`cpuidprobe32`) | Hidden: XSAVE/OSXSAVE/AVX/AVX2 = 0 | **Shown** with `ARM64SHOWAVX`: all four = 1 | — |
| Inline hook of `d3d11!D3D11CreateDevice` / `dxgi!CreateDXGIFactory1` from x64 (`arm64x-hook64`) | **Works and restores**, flush or no flush. The exports start with Microsoft's ARM64X fast-forward sequence `48 8B C4 48 89 58 20 55 5D E9 rel32` | — | Inline hooking works under FEX (2026-09-06) |

### What each headline result means, and what it does not

- **id Tech 4's OpenGL precondition is met here.** A 32-bit x86 program gets a GL context from
  the real NVIDIA driver. That removes the blocker FEX hits on DGX, *for this platform*. It says
  nothing about whether Quake 4 or Prey then pass `Sys_FPU_StackIsEmpty()`; that is the game test.
- **Prism's default x87 is not 80-bit, and its 80-bit mode is the most SDM-faithful x87 measured
  in this project so far.** `ARM64ENABLESTRONGFLOAT` fixes precision and brings back the `PE`
  flag. It is also the **first implementation to give the SDM's `C1 = 1` after a rounded-up
  store** (`PUC1 = 0x200`). FEX, Box64, qemu-i386 TCG and Prism's own default all give 0. That
  is still emulator evidence, not silicon. `x87sw.32.expect` rightly keeps `PUC1` marked
  unconfirmed.
- **For old x87-heavy games on RTX Spark, `ARM64ENABLESTRONGFLOAT` is the first setting to try.**
  This is a hypothesis to test per title, not a recommendation yet.
- **The ReShade/OptiScaler injection chain is not ruled out on Windows on Arm.** The primitive it
  rests on, x64 inline patches of ARM64X system DLL exports, works under Prism. This is **not** a
  claim that ReShade or OptiScaler run here. A 5-byte `rel32` jump from the exe to these exports
  would not reach (distance about `0x6d6900b47`), so a hooker needs a nearby trampoline, as
  MinHook allocates.
- **32-bit and 64-bit processes see different CPUs.** 32-bit: vendor "Virtual CPU ", family 15,
  no AVX unless `ARM64SHOWAVX`. 64-bit: "AuthenticAMD", family 21, AVX2. A game that branches on
  the vendor string can behave differently depending on its bitness. NVIDIA's porting guide says
  XSAVE/OSXSAVE are unavailable in 32-bit emulation. That is true **by default**, and not with
  `ARM64SHOWAVX`.

## Prism's per-exe settings can be set from a script

Microsoft documents what each emulation setting does but not its registry name.

- The settings live in `HKCU\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers`.
  The value name is the exe's full path and the data is `~ FLAG …`.
- The complete set of names on build 28000 is the 15 `ARM64*` strings in
  `C:\Windows\System32\acppage.dll`, the Compatibility property page.
- `tools/win/Set-PrismFlags.ps1` (now `tools/Windows-on-ARM-Tools/prism-flags/`, in the separate Windows-on-ARM-Tools repo)
  sets, reads back and clears them. It writes exactly what the
  dialog writes, preserves unrelated compat layers, and refuses unknown names.
- Two flags are **verified end to end**: the dialog writes the name, the script writes the same
  format, and Prism honours it on the next launch with no cache flush.
  - `ARM64ENABLESTRONGFLOAT` (x87prec)
  - `ARM64SHOWAVX` (cpuidprobe32)
- **Update, same day:** all 15 names are now mapped to their dialog options, one-to-one, by
  `Survey-PrismDialog.ps1` (now `tools/Windows-on-ARM-Tools/prism-flags/`) driving the real dialog
  (`evidence/2026-12-01-rtx-spark-day1/prism-dialog-survey.tsv`). That proves which option each
  name *is*. For 13 of them it does not prove what Prism then *does*; that still needs a probe
  per flag.

**Behaviour, measured later the same day** (`evidence/2026-12-01-rtx-spark-day1/flag-matrix/`):
- **10 of the 15 flags have a measured effect.** Beyond STRONGFLOAT and SHOWAVX:
  - HIDEAVX hides AVX and its family from x64.
  - FORCEX86ONLY hides long mode (CPUID and `GetNativeSystemInfo`).
  - CHPEDISABLED loads plain-x86 system DLLs instead of hybrid ones.
  - SINGLECORESPECIFIC pins all threads to one CPU while still reporting 20.
  - INTERNALSELFMODRESTRICTED fixes stale self-modifying code.
  - The presets: Safe = CHPE off; Strict and Very strict = CHPE off + strict SMC.
- **None of the presets enables 80-bit x87.**
- **A Default-mode finding:** a 64-bit process that rewrites the very next instruction and falls
  into it runs the OLD code. 32-bit is correct. Strict self-modifying-code support fixes it.
  Three independent runs.
- **The MP litmus test shows no x86-TSO violation even at "Fast"**, for plain, SSE, x87 and
  string stores. So the multi-core levels had nothing to fix here.
- No effect seen yet for application cache (the admin test is pending), RWX optimisation, the
  two barrier levels, or the lightweight protections (which need an MSVC binary with volatile
  metadata).

**Consequence for method.** `run.json` records `runtime_actual` on DGX. The Windows equivalent is
the exe's `Layers` value at launch. A Prism result without it cannot say which emulator mode
produced it.

## Defects found in our own probes (both fixed in `919248e`)

- `x87top.32.S` read the tag word with `movl` (32 bits). The extra 16 bits are reserved in the
  FNSTENV image. FEX, Box64 and qemu write 0 there and Prism writes `0xffff`. The tag word itself
  (the low half) was always correct. Now `movzwl`.
- `cpuidprobe.c` labelled leaf-1 EDX bit 5 as CX8. Bit 5 is MSR; CX8 is bit 8. Nothing published
  cited the wrong line.

## Tooling findings on Windows

These matter to anyone running this repo's tooling on Windows.

- **The guard hooks failed open, silently.** `python3` on stock Windows is the Microsoft Store
  stub, which exits 49. The hooks discarded that error and allowed everything: test-guards 11/20,
  with all 9 failures in must-block cases. They now fail closed and try `python3`, `python`,
  `py -3` (`f798276`). They also strip CRLF from native Windows Python output (`fc0f439`).
  - **Measured here:** Git Bash's `$(…)` drops `\r`, while `read -r` keeps it. That is why only
    the `read`-loop cases failed on this machine. `fc0f439`'s message calls this inferred; this
    note is the measurement.
  - Current state: `test-guards.sh` 38/38 in both passes under Git Bash (`a491f81`).
- **The python.org installer does not create `python3.exe`.** `python3` stays the Store stub
  even after a real install.
- **A process inherits the PATH of whatever launched it.** Relaunching Claude Code from a shell
  opened before the Python install kept the stale PATH, so the fail-closed hooks (correctly)
  blocked every Bash call until a fresh shell was used.
- **pwsh 7.7 defaults to `$PSNativeCommandArgumentPassing = 'Windows'`.** In that mode
  `ssh-keygen -N '""'` sets the literal passphrase `""`.
- **Git for Windows "arm64" ships an x86-64 `bash.exe`.** Every hook therefore runs under Prism.
  `uname -m` reports `x86_64` while `MSYSTEM=CLANGARM64`.

## Next

1. **Games, in the transfer note's order.**
   - Quake 4 first, at Default and then with `ARM64ENABLESTRONGFLOAT`, with `logFile 2`, since
     the engine prints its x87 environment before dying.
   - Then RDR2 and Elden Ring as controls for the open DGX diagnoses.
2. ~~**Verify the 13 inferred flag meanings**~~. Done the same day by `Survey-PrismDialog.ps1`.
   Still open: a behaviour probe for each of the 13, before relying on any of
   them.
3. **A Windows `game-run`**: Job Object teardown, PresentMon, and the exe's `Layers` value
   recorded with every run.
