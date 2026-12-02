# DGX Spark: which Proton, and why

> Part of the DGX Spark deep dive. Moved verbatim from the top-level `README.md` on
> 2026-12-01, when the README became a two-platform overview. Nothing below was reworded
> in the move; dates in it are the dates things were found.

### Which Proton on ARM64

Valve now ships **two** Proton 11 builds, and on GB10 the choice is a genuine trade-off:

| Build | Steam AppID | Installed as | What it is | DLSS |
|-------|-------------|--------------|------------|------|
| **Proton 11.0** | `4628710` | `proton-11.0-2c-x86_64` | Ordinary x86-64 Proton — the whole stack runs under FEX, exactly as Proton 10 did | ✅ **Yes** |
| **Proton 11.0 (ARM64)** | `4628740` | `proton-11.0-2c-arm64` | Valve's native-ARM64 Wine PE stack with bundled FEX in an **ARM64EC** configuration | ❌ **Unusable on this rig** — needs a native ARM64 Steam client, [see below](#ab-result-proton-110-arm64-does-not-run-on-this-rig-tested-2026-09-05) |
| Proton 10.0-4 | `3658110` | `proton-10.0-4b` | What NVIDIA's Cyberpunk-on-Spark guide specifies, and what most results in this log were recorded on | ✅ Yes |

The ARM64 build is the architecturally exciting one — dramatically less CPU translation overhead.
But it loses DLSS, and **not for the reason usually cited.**

#### Why the ARM64 build loses DLSS (diagnosed on this rig, 2026-09-05)

*This is a code-plus-filesystem diagnosis — Proton's own resolution logic read against what is
actually on disk — not yet an in-game observation. The final confirmation is still a **TODO**: launch
a DLSS title under the ARM64 build and check whether the DLSS toggle is greyed out.*

[Proton #9439](https://github.com/ValveSoftware/Proton/issues/9439) (filed Feb 2026, still open)
reports that commit `2ee837e` disabled dxvk-nvapi on aarch64 builds. **That is no longer what ships.**
`proton-11.0-2c-arm64` contains real DXVK-NVAPI binaries and the `proton` script's `use_nvapi` path
is fully intact:

```
files/lib/wine/nvapi/x86_64-windows/nvapi64.dll     # 1.4 MB, PE machine 0x8664, "DXVK-NVAPI"
files/lib/wine/nvapi/x86_64-windows/nvofapi64.dll
files/lib/wine/nvapi/i386-windows/nvapi.dll
```

The break is one layer down, in **NGX resolution**. Proton finds the DLSS DLLs by locating whichever
`libGLX_nvidia.so` it has loaded and looking for a `nvidia/wine/nvngx.dll` *sibling* of it
(`get_nvidia_wine_dir()`, ~line 440 of `proton`); if that file is absent the function returns `None`
and every NGX feature silently disables. The two builds resolve to different drivers:

| | x86-64 Proton | ARM64 Proton |
|---|---|---|
| `libGLX_nvidia.so` it loads | RootFS `…/x86_64-linux-gnu/` | **host** `/usr/lib/aarch64-linux-gnu/` |
| looks for | `…/x86_64-linux-gnu/nvidia/wine/nvngx.dll` | `/usr/lib/aarch64-linux-gnu/nvidia/wine/nvngx.dll` |
| present? | ✅ yes — Step 2 puts it there | ❌ **no such directory** |

NVIDIA ships the `nvidia/wine/` NGX bridge DLLs (`nvngx.dll`, `_nvngx.dll`, `nvngx_dlssg.dll`) **only
in the x86_64 driver package**. The aarch64 driver has no equivalent, so on the native-ARM64 path
there is simply nothing for Proton to find. NVAPI is present; the NGX bridge behind it is not.

**Experiment — started 2026-09-05, half-answered.** The obvious thing to try is populating the
missing directory by hand:

```bash
sudo mkdir -p /usr/lib/aarch64-linux-gnu/nvidia/wine
sudo cp ~/.fex-emu/RootFS/Ubuntu_24_04/usr/lib/x86_64-linux-gnu/nvidia/wine/*.dll \
        /usr/lib/aarch64-linux-gnu/nvidia/wine/
sudo chmod 0644 /usr/lib/aarch64-linux-gnu/nvidia/wine/*.dll   # ← don't skip this
```

**Result so far: the path check passes.** With the directory populated, Proton's
`get_nvidia_wine_dir()` is satisfied and it copies `nvngx.dll` + `_nvngx.dll` into the prefix
alongside `nvapi64.dll`. So this half is a genuine **packaging gap**, not a wall.

The `chmod` matters: the RootFS copies are mode `0700`, and `cp` preserves that, so a root-owned
`0700` file makes Proton die with
`PermissionError: [Errno 13] ... '/usr/lib/aarch64-linux-gnu/nvidia/wine/_nvngx.dll'`.

**Still unanswered:** whether DLSS actually *initialises* through it. Expect not — `nvngx.dll` is the
Wine-side shim that `dlopen`s the *Linux* `libnvidia-ngx.so`, so an ARM64 unix side wants an
**ARM64 PE** `nvngx.dll` that NVIDIA does not ship. Confirming needs a DLSS-capable title launched
under the ARM64 build **through Steam** (a hand-driven `_v2-entry-point` run resolves the NVIDIA
libraries differently and cannot answer this).

> ✅ **Removed 2026-09-06.** The experiment concluded (Proton 11 ARM64 turned out unusable for
> unrelated reasons — no aarch64 Steam client), so the directory was pure liability: hand-made,
> unmanaged by any package, and able to change what the *x86-64* Proton resolves. Verified after
> removal that the driver (580.173.02), `libnvidia-ngx.so`, `nvidia/xorg/` and — critically — the
> **RootFS x86-64 bridge** (`_nvngx.dll`, `nvngx.dll`, `nvngx_dlssg.dll`, the one that actually makes
> DLSS 4 work under Proton) were all untouched. Recreate it with the recipe above only if a native
> ARM64 Steam client ever ships.

#### Proton 11.0 x86-64 — confirmed running on GB10 (2026-09-05)

First Proton 11 result for this log. **Esoteric Ebb** (Unity 6 / IL2CPP, DX11 — already logged as
known-good on Proton 10.0, so a clean A/B control) launched and ran under
`proton-11.0-2c-x86_64`, with the GPU visible all the way down the stack:

```
Proton: 1788504981 proton-11.0-2c-x86_64
depot: 4.0.20260805.254769          pressure-vessel: 0.20260805.0
info:  DXVK: v2.7.1-498-ga6764047e587178
info:  Found device: NVIDIA GB10 (NVIDIA 580.173.2)
```

**What this establishes:** Proton 11.0-2c x86-64 creates a prefix, initialises DXVK 2.7.1, enumerates
the real GB10 through FEX + the Steam Linux Runtime 4.0 container, and launches an IL2CPP Unity
title, which then kept running until deliberately killed.

**What it does NOT establish — do not read this as a "Tested" row:** no framerate, settings or
sustained-play observation was taken, and the run was driven from a shell rather than through the
Steam library. Esoteric Ebb has no DLSS, so it says nothing about NGX either. **TODO:** re-run it as
a normal Steam launch and record a real performance verdict before moving the table row off
Proton 10.0.

Two process-level lessons from that run, both worth obeying:

- **Never launch a Proton game under `timeout`.** Killing the launcher does *not* kill the game —
  Wine reparents the tree and `Esoteric Ebb.exe`, `xalia.exe` and `wineserver` kept burning ~55% CPU
  after the "test ended", which (on a box whose Steam UI renders in software) made the whole desktop
  crawl. Shut a test down properly:
  ```bash
  "$STEAM/steamapps/common/Proton 11.0/files/bin/wineserver" -k
  # if anything survives, kill the tree by PID:
  kill -9 $(ps -eo pid,args | grep -E 'Proton 11.0/files|<Game>.exe' | grep -v grep | awk '{print $1}')
  ```
- **`proton run` must go through its runtime container.** Bare, it prints `fsync: up and running` and
  exits 1 with no log even under `PROTON_LOG=1`. Driving `_v2-entry-point` by hand works for a smoke
  test but resolves the NVIDIA libraries differently from a real Steam launch, so it is **not** a
  valid way to test NGX/DLSS behaviour — use Steam for that.

#### Making Proton 11.0 (ARM64) selectable at all

`Proton 11.0 (ARM64)` is **not in Steam's compat-tool registry**. Steam's Steam Play tool list lives
in appinfo for app `891390` → `extended/compat_tools`, and on this client it contains only:

| internal name | AppID | display name |
|---|---|---|
| `proton_experimental` | 1493710 | Proton Experimental |
| `proton_11` | 4628710 | Proton 11.0-2 |
| `proton_10` | 3658110 | Proton 10.0-4 |
| `proton_9` … `proton_37`, `proton_hotfix` | … | older branches |

`4628740` appears nowhere in it — so the Compatibility dropdown will not offer the ARM64 build on a
normal desktop client (presumably it is surfaced only on ARM64 Steam devices like the Steam Frame).
Installing it is not enough; register it yourself as a custom tool:

```bash
mkdir -p ~/.steam/root/compatibilitytools.d/proton_11_arm64
cat > ~/.steam/root/compatibilitytools.d/proton_11_arm64/compatibilitytool.vdf <<'EOF'
"compatibilitytools"
{
  "compat_tools"
  {
    "proton_11_arm64"
    {
      "install_path" "/home/<user>/.local/share/Steam/steamapps/common/Proton 11.0 (ARM64)"
      "display_name" "Proton 11.0 (ARM64)"
      "from_oslist" "windows"
      "to_oslist"   "linux"
    }
  }
}
EOF
```

Restart Steam to pick it up. Those registry names are also what `CompatToolMapping` in
`config.vdf` expects — `proton_11`, `proton_10`, `proton_experimental`, `proton_11_arm64` — so with
Steam **closed** you can set a per-game tool without going near the dropdown:

```
"CompatToolMapping"
{
    "2057760" { "name" "proton_11"  "config" ""  "priority" "250" }
}
```
(key `"0"` sets the global default.)

**Default to Proton 11.0 x86-64 (`4628710`) for anything demanding.** On a part whose defining
bottleneck is 273 GB/s of memory bandwidth, losing MFG costs far more than the CPU translation the
ARM64 build saves. Reach for the ARM64 build on CPU-bound titles that never wanted DLSS anyway —
simulation, strategy, older engines — where it should be a clear win. All three are installed here;
pick per-game in Properties → Compatibility.

#### A/B result: Proton 11.0 (ARM64) does not run on this rig (tested 2026-09-05)

Attempted head-to-head with **Esoteric Ebb** (the x86-64 control launched fine — see above). The
ARM64 build **cannot be used on a GB10 running the x86-64 Steam client**, and the reason is
structural, not configuration. Three distinct blockers, in the order they appear:

**1 · Steam refuses to register it.** With the `compatibilitytools.d` shim in place, `compat_log.txt`
says:

```
Registering tool proton_11_arm64, AppID 0
Ignoring tool proton_11_arm64 as it's for a different target platform linux arm64.
```

This is deliberate: `ubuntu12_32/steamclient.so` carries two separate format strings — a generic
*"different target platform %s."* and a dedicated *"...%s arm64."*. Steam-under-FEX identifies as
x86-64, so arm64-targeted tools are filtered out by design. **A compatibilitytools.d shim does not
work around this.**

**2 · Launching it outside Steam hits the user-namespace restriction.** pressure-vessel fails with
`bwrap: setting up uid map: Permission denied`, because Ubuntu 24.04 ships
`kernel/apparmor_restrict_unprivileged_userns = 1`.

> **Workaround, no sudo needed:** the `steam` AppArmor profile grants `userns,`, and you can enter it
> unprivileged:
> ```bash
> aa-exec -p steam -- <the _v2-entry-point command>
> ```
> Worth knowing generally. Note the *x86-64* runtime appeared to work without this only because Steam
> had already built a container under `SteamLinuxRuntime_4/var/tmp-*`; the arm64 runtime had no
> `var/` at all and had to create a fresh namespace.

**3 · With the container solved, ARM64EC + FEX genuinely initialises — then dies at Steamworks.**
This is the encouraging part. The stack really does come up natively:

```
Proton: 1788505046 proton-11.0-2c-arm64
PATH:   .../Proton 11.0 (ARM64)/files/bin-arm64/      ← native ARM64 Wine
Loaded  L"C:\windows\system32\libarm64ecfex.dll": builtin
I 24 FEX: Loaded FEXUnixLib
```

The prefix built completely (823 files in `system32`). Then:

```
err:steamclient:steamclient_init unable to load native steamclient library
err:msvcrt:_wassert (L"!status", "..\src-lsteamclient\steamclient_main.c", 375)
```

**Every `steamclient.so` in the Steam installation is x86-64 or i386 — there is no aarch64 build**
(`ubuntu12_32`, `steamrt32`, `linux32` are i386; `steamrt64`, `linux64` are x86-64). The game aborts
on the assert. It never reached DXVK, so no device enumeration and nothing to say about DLSS.

**Conclusion: Proton 11.0 (ARM64) needs a native ARM64 Steam client.** It is built for ARM64 Steam
hardware (Steam Frame), and both halves it depends on — compat-tool registration and the Steamworks
API — are architecturally absent from an x86-64 client under FEX. This is not something to configure
around; it needs Valve to ship an aarch64 Steam client for desktop Linux.

That also makes the [NGX gap](#why-the-arm64-build-loses-dlss-diagnosed-on-this-rig-2026-09-05)
moot in practice for now — you cannot get far enough for DLSS to matter. It stays documented because
it becomes live again the moment a native ARM64 client exists.

**Practical upshot: use Proton 11.0 x86-64 (`4628710`). The ARM64 build is currently unusable here**,
CPU-bound titles included. Keep it installed as a canary — retest when Valve ships an aarch64 client.

**TODO:** once a native ARM64 Steam client exists, redo this head-to-head on one CPU-bound title
(Stellaris/Factorio-shaped) and one GPU-bound DLSS title, and record the split.

#### Proton 11 regression on Half-Life 2 (2026-09-05)

**Measured, on this rig, by AGB — Proton 10.0-4b is clearly better than Proton 11.0-2c for HL2.**

| Proton | Result |
|--------|--------|
| **10.0-4b** (`proton_10`) | **Smooth.** |
| **11.0-2c x86-64** (`proton_11`) | First launch unplayable; second launch improved but **still markedly slower and choppier than 10**, with audio glitching tracking the frame-time spikes. |

**Why the second run matters:** the first Proton 11 launch was confounded — switching Proton version
empties `shadercache/220/DXVK_state_cache/`, so every pipeline compiled at draw time, *and* Fossilize
was saturating all 20 cores (load average **18.5**) during play. That first result proves nothing. The
**second** run, with caches warm and the box otherwise idle, is the real measurement — and it was
still worse than 10.

**Scope: this is a Half-Life 2 result only.** It has not been retested on any other title, so treat it
as a per-title caveat, not a blanket verdict on Proton 11. Source-engine-specific and general
regressions are both consistent with one data point. **TODO:** repeat on a second title (Esoteric Ebb
is the obvious control — already known-good on both 10 and Experimental) before generalising.

> **Method note for future A/Bs:** always take the *second* run of each Proton version. A first launch
> after a version switch measures shader compilation, not the runtime. Check
> `ls shadercache/<appid>/DXVK_state_cache/` is non-empty and `uptime` is quiet before believing a
> number.
