# `tools/` — what each one is for, and the mistake it exists to prevent

Every tool here was written after something went wrong. The header comment of each
script names the specific failure it prevents; this page is the index, organised by
**what you are trying to do**, not alphabetically.

Two conventions hold throughout:

- **No `sudo`.** Anything needing root is handed to you as a `! sudo ...` command to run
  yourself. Nothing installs system-wide; build tools unpack into `~/dgx-gaming-work/`.
- **Idempotent and re-runnable.** Most take `DRY_RUN=1` or `--undo`.

---

## 1. Testing a game

**Start here. Never launch a game by hand.** A hand-launch once orphaned a Wine tree that
burned ~55% CPU for 1h46m and made the desktop unusable.

| Tool | Use it when |
|---|---|
| **`game-run.sh <appid>`** | Any test launch, always. Runs the game in a systemd cgroup scope (atomic teardown — Wine cannot reparent out), records the JIT that actually ran it, archives its own logs, writes `run.json`. |
| **`idtech4-prep.sh <appid>`** | Before testing any id Tech 4 title. Arms the diagnostic config that made the engine print its own x87 state. |
| **`ab-runtime.sh <appid> [secs]`** | You want to know whether FEX or Box64 is responsible. Runs both, reports side by side. |
| **`run-report.sh [rundir]`** | After any run. Reads the archived evidence and checks every failure signature this project has hit. |
| **`watch-run.sh`** | A run is in progress and you need to know if it is alive or hung. |
| **`experiment.sh`** | A controlled A/B where config changes are part of the result. |
| **`bench-ab.sh`** | Comparing two Protons on one title. Take the **second** run of each — a version switch empties the shader cache. |

### The launch environment, and why it matters

`game-run.sh` launches Proton **directly** rather than via `steam -applaunch`. That is not a
refactor: `-applaunch` is an IPC request to the Steam daemon, which spawns the game with
*its* environment, so every variable the tool set was silently dropped. Five runs produced
GPU telemetry (from our own process) and **zero** MangoHud CSVs before anyone checked.

Useful knobs:

```
RUNTIME=auto|fex|box64   which JIT. `auto` follows binfmt (Box64 here) and says so.
SECONDS_MAX=N            auto-stop after N seconds
LAUNCH_OPTION=option1    a non-default launch entry (see appinfo.py --launch)
DRY_RUN=1                pre-flight only, prints the exact chain it would run
PROTON=proton_10         expect a specific compat tool
NO_PROTON_LOG=1          skip PROTON_LOG (on by default; the corpus needs it)
```

### `run.json` — every run describes its own conditions

The single most expensive error in this project was writing up a session as FEX when
`binfmt_misc` had handed it to Box64. Evidence and conditions were stored separately, so
attribution had to be *reconstructed* later — and reconstruction is guessing. Each run now
writes a manifest recording `runtime_requested` **and** `runtime_actual` (read from
`/proc/<pid>/exe`), the Proton, the container, the exe, and the load at start, alongside an
archived copy of that run's `proton.log` and `qconsole.log`.

If `runtime_actual` is `unknown`, **the run cannot be attributed to a JIT.** That is not a
formality: `PROTON_LOG` writes to `~/steam-<appid>.log` and the next run overwrites it,
which already destroyed the only record able to say which translator produced the original
id Tech 4 x87 crash. That question is now permanently unanswerable.

---

## 2. Checking a claim before you publish it

| Tool | Use it when |
|---|---|
| **`signature-check.sh '<log line>'`** | **Before citing any log line as a root cause.** Greps every Proton log, resolves each title's status from `docs/dgx/RESULTS.md` (`STATUS_FILE=` overrides), and refuses the claim if a *working* title emits the same line. |
| **`run-both.sh <cmd>`** | Any claim naming a runtime. Also `--which`, which says who binfmt would hand an x86 ELF to. |
| **`isa-probe.sh [filter]`** | Testing a CPU-semantics hypothesis. Freestanding probes whose correct answers come from the Intel SDM. |
| **`setup-x86-linux-cross.sh`** | Building a native x86 Linux ELF here (an upstream reproducer, or any probe that needs glibc and pthreads). Ubuntu's own cross gcc into a local prefix, no sudo. `FEXBash -c gcc` is NOT an x86 compiler: it falls through to the host's aarch64 gcc. |
| **`check-links.py`** | After moving or renaming ANY Markdown section. Checks every relative link and `#anchor` in tracked `.md` files against GitHub's heading slugs; `--anchors` lists them for a before/after diff. A dead anchor on GitHub fails silently (the page just opens at the top). |
| **`img-diff.py ON.png OFF.png`** | When a feature is supposed to change pixels. Prints mean absolute difference and the share of pixels over 0/4/16/48, and writes an amplified difference image. `--crop` keeps HUD text and moving foliage out of the numbers. Take an OFF/OFF pair first: that is the noise floor. |

**Why `signature-check.sh` exists.** `vkGetPhysicalDeviceDescriptorSizeEXT` was cited for
months as the root cause of three AAA titles. Cyberpunk 2077 emits it 16 times and runs
fine; Daikatana emits it 4 times and runs excellently. One `grep` against a working game's
log would have caught it on day one. Exit 1 = refuted, 2 = not found (*nothing to
conclude*, never a silent pass), 4 = no verdict: the results file yielded no WORKS or no
FAILS rows (`STATUS_FILE` points it elsewhere), or the tool itself errored. Before
2026-12-01 a crash exited 1, so it read as "refuted": an uninstalled Cyberpunk 2077 had
no appmanifest, its log had no name, and the check died half-way through its own
acceptance case. Names now fall back to `appinfo.py`.

**Why both runtimes, always.** Different wrong answers ⇒ the translator is implicated.
*Identical* wrong answers ⇒ suspect the test — a hook test here once failed the same way
under both JITs because it clobbered its own jump target.

---

## 3. Diagnosing a failure

| Tool | Use it when |
|---|---|
| **`check-stack.sh`** | First thing when anything is wrong, and after any system change. 19 checks including traps invisible to the naive ones. |
| **`run-report.sh`** | A run failed and you want the known signatures checked for you. |
| **`wine-dll-loadtest.sh`** | A DLL fails to initialise. Reports the **owning module** of the fault, not just "it failed". |
| **`capture-hang.sh`** | A game is wedged. Note: under FEX the backtraces are unsymbolizable JIT addresses — the wchan census is the useful part. |
| **`find-logs.sh <appid>`** | You need the evidence and cannot remember where this engine puts it. Prints every log/dump/prefix path for a title, marking which exist — absence is itself diagnostic. See [`../docs/DIAGNOSTICS.md`](../docs/DIAGNOSTICS.md). |
| **`config-snapshot.sh save\|diff`** | Before and after any experiment. OptiScaler rewrites its ini on exit; Cyberpunk re-enables Frame Generation by itself. |
| **`dlssnr-control-run.sh <layer>`** | Bisecting a hang against an injection chain. Run `baseline` first — always. |

---

## 4. Building things

| Tool | Use it when |
|---|---|
| **`setup-mingw.sh`** | You need to build a Windows PE. `MINGW_ARCH=i686` for 32-bit. |
| **`setup-mangohud-x86.sh`** | You want frametime CSVs. The distro package is `mangohud:arm64` and **cannot** instrument a translated x86 game. |
| **`fex-build.sh`** | Building FEX from source. clang only; never installs over `/usr`; **gates the result on `isa-probe.sh`**. |
| **`make-launcher-shim.sh <launcher> <target>`** | The engine works but the launcher doesn't. Builds a ~10 KB stand-in that starts the real exe and waits. |
| **`fex-inject-tests.sh`** | Testing whether Windows-side injection survives translation. |
| **`build-rtx-spark-kit.sh`** | Preparing for the RTX Spark (Windows on Arm, Prism). Builds the isa-probes as PE32 (only their two syscalls rewritten), plus the WGL/CPUID/x87-context/namedobj/hook probes, into one folder with a PowerShell grader. `SMOKE=1` verifies the port under Wine/FEX first. |
| **`build-optiscaler-nr.sh` / `build-dlssnr-addon.sh`** | The DLSS-5 Neural Rendering work. |
| **`optiscaler-nr-arm.sh status\|arm\|disarm <appid> <exe-dir>`** | Puts the OptiScaler + NR rig into a game and takes ALL of it out again, from a manifest of what it placed. Refuses to overwrite a file it did not place. The NR model is symlinked from your own retail copy, never copied. `status` prints the hashes to record with a result. |

---

## 5. Planning and metadata

| Tool | Use it when |
|---|---|
| **`pick-test-game.sh <api>`** | **Before installing anything** to test a graphics hypothesis. Guessing from memory once cost 36 GB and 45 minutes, and pulled a native Linux depot useless for a Windows-side test. |
| **`save-workflow-report.sh <output.json>`** | A multi-agent workflow finished. Persists its synthesis into `notes/` with a provenance header (agents, tokens, tool calls), because those runs cost ~1-2M tokens each and otherwise vanish with the job. |
| **`appinfo.py <appid> --launch\|--name\|--json`** | Anything you need from Steam's own metadata: real download sizes, depots, and **launch entries** (this is how NBA 2K27's "without EAC (offline only)" entry was found). |
| **`setup-steamcmd.sh`** | You need ONE depot's files, or an app's metadata, without a full install and without touching the running Steam client. Installs Valve's SteamCMD into a local prefix and generates `steamcmd-fex`, which runs it under FEX explicitly (it is a 32-bit x86 ELF; by path it would go to whatever binfmt picks). Most depots need the owner's login: the owner types it, never an agent. |

---

## 6. System

| Tool | Use it when |
|---|---|
| **`safe-proc.sh {list\|wait\|kill} <pattern>`** | **Any time you would reach for `pgrep -f` or `pkill -f`.** Those match your own shell, because the pattern is in its command line. That happened three times here, twice *after* a written rule forbade it. `MIN_THREADS=N` filters out wrappers. |
| **`sync-rootfs-nvidia.sh`** | After any `apt` run that touched the driver. A bump silently desyncs the RootFS's x86 NVIDIA libs and breaks DLSS/NGX in non-obvious ways. |
| **`fix-steam-launcher.sh`** | The Steam desktop icon does nothing. Valve's `bin_steam.sh` runs `FEXBash $0 "$@"`, so dash chokes on `[[`. `--undo` reverts. |

---

## 7. Probe sources

- **`tools/probes/wgl/`** — the WGL pixel-format probe that localised FEX's id Tech 4 blocker to
  `SetPixelFormat` in ~130 lines, with no game involved.
- **`tools/probes/`** — the hand-written probes (x87 tag word and EMMS/MMX, CPUID, the
  Wine-CRT loader harness, the original Cyberpunk launcher shim). These lived outside version
  control in `~/dgx-gaming-work/` until 2026-09-07, which caused a later session to
  **rebuild two of them from scratch** without knowing they existed. See
  [`probes/README.md`](probes/README.md).

- **`tools/isa-probe/`** — freestanding x86 assembly probes plus `.expect` files quoting the
  Intel SDM. Built with the x86 binutils *inside FEX's RootFS* (the ARM64 host has no x86
  assembler at all — a C version was tried first and silently compiled for aarch64).
  Adding a probe is ~40 lines and answers in seconds what a game install answers in 45
  minutes. See `tools/isa-probe/README.md`.
- **`tools/fex-tests/`** — the x87 tag-word and Wine-context probes that settled the id
  Tech 4 investigation, deliberately **our** sources rather than a third party's prebuilt
  binaries.

---

## Enforcement

Three hooks in `.claude/hooks/` block, at the tool call, the things this project keeps
doing to itself: a game launch wrapped in `timeout`, `pgrep -f`/`pkill -f`, a bare
`steam -applaunch`, writes to config files another program owns, and commits whose message
makes a result claim without naming an artifact. Escape hatch: append
`# HOOK_OVERRIDE: <reason>` — deliberate, visible, and it makes you say why.

Run `.claude/hooks/test-guards.sh` after editing any hook: 20 cases, every one a real
command this project runs or a real false positive that actually happened.

### `pick-runtime.py` — which JIT can run this title?

```
tools/pick-runtime.py <path-to-exe> [--gamedir DIR] [--quiet]
```

Answers the question this repo kept answering from memory, and getting wrong. The intuitive rule
— *Box64 for 32-bit, FEX for 64-bit* — is **false**: Half-Life 2 is 32-bit and runs smooth and
maxed at 5120x1440 under FEX, because DX9 goes through DXVK to Vulkan. What FEX cannot do is
**32-bit OpenGL**: it sets 0 of 320 pixel formats for any 32-bit Wine program, so no GL context is
possible (`tools/probes/wgl/wgl-formatsweep32.c`). The axis is the render API.

Two detection details, both learned by testing against titles whose answer we already knew:

- It scans **strings as well as import tables**. Quake-lineage engines call
  `LoadLibrary("opengl32.dll")` from inside `ref_gl.dll`, so nothing imports GL statically and an
  import-only scan reported Daikatana as "no OpenGL" — exactly backwards.
- It does **not** count `ddraw.dll` as a 3D renderer. Quake 4 and Prey both import DirectDraw for
  2D/video while being OpenGL-only; counting it routed two titles we know fail under FEX to FEX.

`game-run.sh` runs it on every launch, records the verdict in `run.json`, and warns when you ask
for the impossible combination. It warns rather than refuses — reproducing a known failure on
purpose is legitimate, and a tool that blocks it just gets bypassed.

**It says nothing about speed.** No FEX-vs-Box64 benchmark has ever been run here; every runtime
claim in this log is functional. For a performance statement use `tools/bench-ab.sh`.

## Late additions (2026-09-08/09)

| tool | what it is for |
|---|---|
| `build-box64-symfix.sh` | builds Box64 with this project's two patches. **Prey and Quake 4 do not reach gameplay on stock Box64.** |
| `box64-swap.sh` | swaps that build in/out of `/usr/local/bin`, which is the only path pressure-vessel's binfmt honours. Refuses to clobber a non-stock backup. |
| `wine-mouse-knobs.sh` | `GrabPointer` / `GrabFullscreen` / `MouseWarpOverride`, via `wine reg`. One at a time. |
| `mousefeel.sh` | measures the mouse path against an X-server control **outside Wine**. Includes the `SPIN-ONE-WAY` phase that finds confinement walls. |
| `x87-fuzz.py` | differential x87 fuzzer (FEX vs Box64) with an SDM occupancy model and minimisation. |
| `save-workflow-report.sh` | persists workflow output into `notes/` with provenance. |

**A rule the mouse work earned:** an instrument that reports success must be checked for having
actually produced an artifact. `mousefeel.sh` reported three confident findings from a control
that was never running, because Wine silently ignored the raw-input flags it registered with. It
now says `CONTROL DEAD` instead. Apply the same suspicion to any probe added here.

## RTX Spark (Windows on Arm): `tools/Windows-on-ARM-Tools/` (2026-12-01)

Run these **on the RTX Spark**, under Windows' own PowerShell 7 or Git Bash. Nothing above this
section runs there: there is no Wine, Proton, FEX or Box64, and x86 code runs under Microsoft's
**Prism**. Results and their limits: `../notes/2026-12-01-rtx-spark-day1.md`.

`tools/Windows-on-ARM-Tools/` is a **git submodule**: the public Windows-on-ARM-Tools repo
([Forgejo](https://hobbygit.aurora.zebeth.ai/HobbyClaude/Windows-on-ARM-Tools), primary; [GitHub](https://github.com/AtomicGaryBusey/Windows-on-ARM-Tools), mirror; MIT), pinned to a tag. These tools are
useful to anyone on Windows on Arm, so they live there. Run `git submodule update --init` after
cloning. `tools/win/` is kept for Windows scripts that are specific to this project.

| Tool | Use it when |
|---|---|
| **`Windows-on-ARM-Tools/prism-flags/Set-PrismFlags.ps1`** | **Before any Prism A/B, and to record which mode a run used.** Sets, shows and clears an exe's per-exe emulation flags (`HKCU\…\AppCompatFlags\Layers`, `~ ARM64…`), the same value the Properties → Compatibility → *Windows on Arm* dialog writes. No admin; `-AllUsers` for HKLM. `-List` shows all 15 names (taken from `acppage.dll`, since Microsoft does not document them), each with its exact dialog label, the architecture the dialog offers it for, and how it is confirmed. All 15 are **dialog**-confirmed by `Survey-PrismDialog.ps1`; 10 of them are also **EFFECT**-confirmed by a probe (`Measure-PrismFlagEffects.ps1`). Reads back every change, keeps unrelated compat layers, refuses unknown names, and warns if a flag the dialog greys out for the exe's architecture is written. Takes `-Path a.exe,b.exe` and wildcards; a path naming an existing file is always literal, commas and `[ ]` included. **A registry value is the request, not the effect:** pair a change with a probe whose answer moves. |
| **`Windows-on-ARM-Tools/prism-flags/Survey-PrismDialog.ps1`** | **After every Windows update**, or whenever a Prism flag's meaning is in doubt. Drives the real *Arm emulation settings* dialog with Win32 messages on throwaway copies of an x86 and an x64 exe, sets exactly one option per round, applies it and reads the registry back. Proves which `ARM64*` name each option writes (on build 28000: one-to-one, all 15). Windows open and close on screen for about two minutes; run it with `pwsh -STA` and don't click in them. |
| **`Windows-on-ARM-Tools/probes/arm64x-export-hook.c`** | Asking whether ReShade/OptiScaler-style hooking can work under Prism. An x64 PE that inline-patches `d3d11`/`dxgi` exports and restores them, and follows the ARM64X fast-forward sequence to its ARM64EC target. Built on the ZGX with `setup-mingw.sh`; there is no toolchain on the laptop. |
| **`isa-probe/win/Check-IsaProbe.ps1`** | Grading the PE32 isa-probes from `build-rtx-spark-kit.sh` against the SDM under Prism. `-MakeVariant NAME` copies the probes; set the flag on the copies with `Set-PrismFlags.ps1` (not the dialog), then run `-Variant NAME`. |
| **`build-community-shaders-arm64.ps1`** | **Community Shaders (Skyrim SE) on Windows on Arm.** The shipped 2.0.1 DLL crashes at startup (`EXCEPTION_ILLEGAL_INSTRUCTION` at a `jmp` in `d3d11.dll`): it inline-hooks D3D COM methods read from vtables, which point at ARM64EC code. Builds CS from source at a pinned commit with `patches/community-shaders-2.0.1-arm64-vfunc-hooks.patch` (vtable slot swap on ARM64), using VS 2026 Build Tools' native arm64-hosted x64 compiler. Checks the DLL is x64 and contains the patch. Replace only `CommunityShaders.dll`/`.pdb` in the Nexus package. Evidence: `../evidence/2026-12-02-skyrimse-cs-arm64ec-crash/` |
| **`win/Set-NgxLogging.ps1`** | **Before running an official DLSS title to see what NVIDIA's runtime actually does** (DLSS 5 NR inputs, insertion point, parameters), for the DGX NR investigation. Sets NVIDIA's own NGX log switches (`HKLM\…\NGXCore` `LogLevel`, `ShowDlssIndicator`, the same values as the DLSS SDK's `utils/ngx_log_*.reg`). Elevated. `-On -Verbose2 -Indicator` before, `-Off` after; `-Off` restores exactly what was there, including absent values. No injection, so it is safe alongside anti-cheat. |

**Windows traps that already cost time here:**
- `python3` on stock Windows is the Microsoft Store stub, and the python.org installer never
  creates `python3.exe`.
- A process inherits the PATH of whatever launched it, so relaunch Claude Code from a fresh
  shell after installing anything.
- pwsh 7.7 passes `'""'` to native programs as two literal quote characters.
- `pwsh -File x.ps1 -Arg A,B` passes `"A,B"` as one string.
- With `core.autocrlf` on, hash the committed blob (`git show HEAD:path | sha256sum`), not the
  working copy.
- `Get-`/`Set-`/`Remove-ItemProperty -Name` treat the name as a **wildcard pattern**. Registry
  values named after file paths, like the AppCompat `Layers` key, must go through .NET
  `RegistryKey`. With the cmdlets, `[v1.2]` in a filename matched a *different* exe.
