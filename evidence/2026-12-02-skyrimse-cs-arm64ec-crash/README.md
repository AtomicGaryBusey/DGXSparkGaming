# Community Shaders 2.0.1 crashes on Windows on Arm; a 31-line patch fixes it (2026-12-02)

RTX Spark (Surface Laptop Ultra, Windows 11 28000, Prism), Skyrim SE **1.6.1170** (downgraded, see
[`../2026-12-02-skyrimse-downgrade-1.6.1170/`](../2026-12-02-skyrimse-downgrade-1.6.1170/)),
SKSE 2.2.6, Address Library, Engine Fixes 7.0.20 + preloader, Crash Logger 1.27.0, Community
Shaders 2.0.1 (Nexus 86492, file 848325). Launched through `skse64_loader.exe` by AGB.

## 1. The crash (top-level files)

Every launch with Community Shaders, 5.6 s in, before the main menu:

```
Unhandled exception "EXCEPTION_ILLEGAL_INSTRUCTION" at 0x7FFECBA3E1D0 d3d11.dll+016E1D0	jmp 0x00007FFE8FB302F8
[ 2] CommunityShaders.dll  imgui_impl_dx11.cpp:595  ImGui_ImplDX11_CreateDeviceObjects
[ 4] CommunityShaders.dll  Menu.cpp:789             Menu::Init
```
(`crash-2026-12-02-08-10-35.log`). Immediately before it, `CommunityShaders.log` logs
`Detouring virtual function tables`.

**Control:** the same install with only Community Shaders disabled reached the menu and loaded
a save (AGB, same session). SKSE, Engine Fixes and Crash Logger all logged "loaded correctly".

## 2. Why

- `d3d11.dll` on this machine is an ARM64X image (machine `0xAA64`, CHPE v2).
  [`ecrange.py`](ecrange.py) reads its code-range map: RVA `0x16E1D0` lies in an **ARM64EC**
  range, and on disk holds `03 00 80 52 …` (`mov w3, #0`, native ARM64). At crash time it held an
  x64 `jmp` to an address outside every loaded module: a Detours trampoline.
  Command: `py -3 -I ecrange.py C:\Windows\System32\d3d11.dll 16E1D0 1C9324`
- CS 2.0.1 `include/PCH.h` `stl::detour_vfunc` reads a method's address from the COM object's
  vtable and calls `DetourAttach` on it. Exports of an ARM64X DLL are x64 fast-forward stubs, which
  x64 Detours can patch ([`../../docs/rtx/PRISM.md`](../../docs/rtx/PRISM.md), measured
  2026-12-01). **Vtable slots are not exports**: they point straight at ARM64EC code. So the x64
  `jmp` is written over native instructions, and the CPU faults on it.
- CS hooks 7 such slots at startup here (swap chain 8/13, device 23, context 14/15/35, and slot 8
  twice); 3 more only in shader-dump or RenderDoc mode. All of them hit the same path.

## 3. The fix and the result (`patched-run/`)

[`../../tools/patches/community-shaders-2.0.1-arm64-vfunc-hooks.patch`](../../tools/patches/community-shaders-2.0.1-arm64-vfunc-hooks.patch)
(GPL-3.0, like CS): when `IsWow64Process2` reports an ARM64 native machine, `detour_vfunc` skips
Detours and calls CS's **own** `Util::VTableHookFallback` (written for Wine/CrossOver), which swaps
the slot pointer and chains to whatever the slot held, so hook order is unchanged. x64 PCs take
the old path. Built from source by
[`../../tools/build-community-shaders-arm64.ps1`](../../tools/build-community-shaders-arm64.ps1).

Tested DLL: SHA-256 `E0341993EAE765E97A07D0317797181FEABDD4125B267CBB92BD77D2BBA2C396`, 2.0.1.0,
x64. (The Nexus original, kept aside: `024A7FB9922AC7182BC0DD420A4032A8E4A4351AC7C368902681552265192F97`.)
MSVC builds are not byte-reproducible, so a rebuild has a different hash.

`patched-run/CommunityShaders.log`:
```
[I] [Hooks] ARM64 host detected: D3D/DXGI virtual functions are hooked by vtable slot swap, not Detours
[W] [Hooks] Detours could not patch virtual slot 13 (error 50); swapped the vtable slot in place
... slots 8, 35, 8, 23, 14, 15 the same
```
(The `[W]` wording is the fallback's own; error 50 = `ERROR_NOT_SUPPORTED`, the patch's marker
for "skipped on purpose".) Zero `[E]`/`[C]` lines. AGB: reached the menu, the shader cache built in
about 30 s, the game played. No crash log was written.

## What this does not show

- **No performance claim.** No frame-time capture was taken.
- **Visual correctness unverified** beyond AGB seeing the game run. No feature A/B yet.
- Only the CS core was tested. The add-ons (Upscaling, Frame Generation, and the rest) are not
  installed yet. The Upscaling add-on's D3D12 path may hook other objects.
- The `IsWow64Process2` behaviour (an emulated x64 process sees `nativeMachine` = ARM64) is
  shown by the log line above on this build of Windows only.
