# RTX Spark day one: the probe kit under Prism (2026-12-01)

The first measurements on an RTX Spark. Nothing in this folder involves FEX, Box64, Wine or
Proton: x86 code ran under **Microsoft Prism** on Windows 11. The write-up, with what each result
does and does not establish, is in `notes/2026-12-01-rtx-spark-day1.md`.

> **Paths:** this folder names tools by their path on 2026-12-01, `tools/win/…`. They have since
> moved to the separate Windows-on-ARM-Tools repo, which is checked out here as the submodule
> `tools/Windows-on-ARM-Tools/` (`prism-flags/` for the PowerShell tools, `probes/` for the C
> sources), with their history intact.

## Conditions (variables on this platform, unlike DGX Spark: record them with every result)

| | |
|---|---|
| Machine | Surface Laptop Ultra (`Win32_ComputerSystem.SystemFamily` = `Surface`) |
| GPU | PCI `VEN_10DE&DEV_2E03&SUBSYS_01091414&REV_A1`, reported as "NVIDIA RTX Spark N1X (6144-core Blackwell RTX GPU)" |
| Driver | 32.0.16.2147. OpenGL reports `4.6.0 NVIDIA 621.47` |
| OS | Windows 11 Pro 26H1, build 28000.3620, ARM64 |
| CPU | 20 cores, 20 logical processors |
| Memory visible to Windows | 64.0 GB. The 64/64 system/GPU split is **inferred**, not read from the NVIDIA app |
| Power | Balanced plan, on AC |
| How read | CIM (`Win32_ComputerSystem`, `Win32_OperatingSystem`, `Win32_Processor`, `Win32_VideoController`), registry `CurrentVersion` |

## The binaries

Built on the ZGX by `tools/build-rtx-spark-kit.sh`, never on this machine.

- **Kit 1** is the 2026-11-12 build. It was copied by hand; the zip sha256 was
  `30c27652…6c21` and all 12 `.exe` hashes matched the list the ZGX sent separately.
  `kit1/exe-sha256.txt` also lists the eight Prism-variant copies made with
  `Check-IsaProbe.ps1 -MakeVariant`. Two defects in kit 1's probes were found here and fixed in
  `919248e`:
  - `x87top.32` read 32 bits where the tag word is 16.
  - `cpuidprobe` labelled EDX bit 5 as CX8.
- **Kit 2** is the 2026-12-01 rebuild. It was pulled over SSH; the zip sha256 was
  `b70b3680…d333`, and all 29 files matched `MANIFEST-contents.sha256`.
  It adds `x87prec.32`, `x87sw.32`, `arm64x-hook64` (`tools/win/arm64x-export-hook.c` at the time; now `tools/Windows-on-ARM-Tools/probes/`) and
  `fmt32/fmt64 -v`.

Every probe's answers come from the Intel SDM or its own source header.

## Files

| File | What it is |
|---|---|
| `kit1/isa-probe-results.tsv` | `Check-IsaProbe.ps1`, kit 1, variants `default`, `fp80`, `newcpu` (27 rows each) |
| `kit2/isa-probe-results.tsv` | `Check-IsaProbe.ps1`, kit 2, variants `default` and `fp80` (43 rows each). This is the falsifiable pair for `x87prec.32` and `x87sw.32` |
| `kit2/cpuidprobe32-default.out.txt`, `kit2/cpuidprobe32-showavx.out.txt` | The same 32-bit CPUID probe without and with `ARM64SHOWAVX`. Leaf-1 EBX bits 24–31 are the APIC ID, which varies with the core the probe ran on: that difference is noise |
| `prism-layers-hkcu.tsv` | **Proof of which Prism mode each variant ran in.** One entry per copy in `HKCU\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers`, each with exactly one flag: `ARM64ENABLESTRONGFLOAT` ("Disable floating point optimization") or `ARM64SHOWAVX` ("Show newer emulated CPU features"). The unsuffixed probes carry none. Kit-1 entries were set **by hand in the Properties dialog**; kit-2 entries were set **by `tools/win/Set-PrismFlags.ps1`**, with no dialog involved. Both are in the identical `~ FLAG` format. Paths are shortened to `%USERPROFILE%` |
| `prism-dialog-survey.tsv`, `prism-dialog-survey.log.txt` | **Which registry flag each dialog option writes**, measured by `tools/win/Survey-PrismDialog.ps1`, which drove the real "Arm emulation settings" dialog on throwaway x86 and x64 copies, one option per round. All 15 `ARM64*` names map one-to-one to options. Only the Properties OK applies; the dialog's own OK writes nothing. Defaults (group "Default", multi-core "Fast", "Use advanced settings" alone) write nothing. The x86-only options are greyed out for the x64 copy (`DISABLED`). The log lists the dialog's control ids and labels. Run twice with identical output |
| `flag-matrix/` | **What each Prism flag measurably changes.** Two runs of `tools/win/Measure-PrismFlagEffects.ps1` (now `tools/Windows-on-ARM-Tools/prism-flags/`) (every probe x every flag, noise-masked, positive controls fired), with a per-flag summary in its README. 10 of 15 flags have a measured effect |
| `kit3-prism-probes/` | Default-mode output of `prism-env`, `prism-smc` and `prism-memorder` (32 and 64 bit, built on the ZGX from `d08a189` + `-msse2`; hashes in `exe-sha256.txt`) |
| `kit1/wglpf32.out.txt`, `kit1/fmt32.out.txt`, `kit1/fmt64.out.txt` | 32-bit OpenGL: pixel formats, `SetPixelFormat`, context, GL strings |
| `kit2/fmt32.out.txt`, `kit2/fmt64.out.txt` | The same sweep with `-v`: every refused format and its flags |
| `kit1/x87ctx32.out.txt` | x87 state across Win32 calls, exceptions and a VEH returning `EXCEPTION_CONTINUE_EXECUTION` |
| `kit1/namedobj32.out.txt` | File and named-object collision error codes |
| `kit1/cpuidprobe32.out.txt`, `kit1/cpuidprobe64.out.txt` | CPUID as a 32-bit and as a 64-bit process (kit 1: the "CX8 bit 5" line is really MSR) |
| `kit1/hook64.out.txt` | Inline hook of a function in the probe's **own** exe. Does not test system DLLs |
| `kit2/arm64x-hook64.out.txt` | Inline hook of `d3d11!D3D11CreateDevice` and `dxgi!CreateDXGIFactory1` from an x64 process. Its jump-follower stopped at hop 1, because the fast-forward sequence's jmp is at +9 |
| `kit2/arm64x-hook64-v2.out.txt` | The same probe rebuilt from `cd28e1f` (exe sha256 `d2f63802…7e7a`, 0 warnings with `-Wall -Wextra`). Follows the jmp at +9: `D3D11CreateDevice` → `d3d11.dll+0x1342b0` (predicted before the run), `CreateDXGIFactory1` → `dxgi.dll+0x122900`. Both targets open with an ARM64 prologue: `d503237f` (PACIBSP), then STP pre-index (`a9bc53f3` = `stp x19,x20,[sp,#-64]!`; `a9be7bfd` = `stp x29,x30,[sp,#-32]!`). So each x64 entry stub jumps straight into native ARM64EC code in the same DLL. Hook verdict unchanged |

Every `.out.txt` is the probe's stdout with CRLF normalised to LF and nothing else changed.
