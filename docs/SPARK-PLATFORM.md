# Spark platform specifications — the single source of truth

**Hardware facts belong here and nowhere else.** `README.md` used to carry its own spec table;
it now links here instead, because two copies of the same numbers drift and the first symptom of
drift is somebody trusting the stale one. If you are about to write a hardware fact into another
file, link to this one instead.

Written 2026-09-08, when the Spark Game Launcher planning made it necessary to state precisely
which facts are properties of *the platform* and which are properties of *this box*.

## The two machines, side by side

Both are GB10 superchips running NVIDIA DGX OS, spec-identical at the SoC level (CPU, GPU,
memory, AI compute). Differences are storage, chassis, display outputs and wireless revision.
**Every compatibility finding in this project transfers between them**, because the translation
stack runs on identical silicon.

This testing spans two **GB10 Grace Blackwell** machines. The HP ZGX Nano G1n is a variant of
the NVIDIA DGX Spark — both are built on the *same* GB10 superchip and ship NVIDIA DGX OS, so
they are spec-identical at the SoC level (CPU, GPU, memory, AI compute). The differences are in
storage, networking, display outputs, and chassis. **Every compatibility finding in this
document transfers between the two**, since the translation stack runs on the identical SoC.

| Spec | NVIDIA DGX Spark (Founders Edition) | HP ZGX Nano G1n AI Station |
|------|-------------------------------------|---------------------------|
| **SoC** | NVIDIA GB10 Grace Blackwell Superchip | NVIDIA GB10 Grace Blackwell Superchip |
| **CPU** | 20-core Arm: 10× Cortex-X925 + 10× Cortex-A725 (aarch64) | 20-core Arm: 10× Cortex-X925 + 10× Cortex-A725 (aarch64) |
| **GPU** | NVIDIA GB10 Blackwell — 6,144 CUDA cores, 48 RT cores, Vulkan 1.4 | NVIDIA GB10 Blackwell — 6,144 CUDA cores, 48 RT cores, Vulkan 1.4 |
| **AI compute** | 1,000 TOPS FP4 (≈1 petaFLOP) | 1,000 TOPS FP4 (≈1 petaFLOP) |
| **Memory** | 128 GB unified LPDDR5x, 273 GB/s | 128 GB unified LPDDR5x, 273 GB/s |
| **Storage** | 4 TB NVMe M.2 | **1 TB** NVMe M.2 SSD (this unit; HP also offers 2 TB / 4 TB) |
| **Wired net** | 10 GbE RJ-45 + ConnectX-7 dual QSFP (200 Gbps) | Realtek RTL8127-CG 10 GbE + ConnectX-7 dual 200GbE QSFP112 |
| **Wireless** | Wi-Fi 7, Bluetooth 5.3 | Wi-Fi 7 (2×2), Bluetooth 5.4 |
| **Display / USB-C** | HDMI 2.1 + 4× USB-C (1× 240 W PD, DP alt mode) | HDMI 2.1a (8K@30) + 3× USB-C 3.2 @ 20 Gbps with **DisplayPort 1.4a** alt mode (8K@60) |
| **OS** | NVIDIA DGX OS (Ubuntu-based) | NVIDIA DGX OS (Ubuntu-based) |
| **Dimensions** | 150 × 150 × 50.5 mm, 1.2 kg | 150 × 150 × 51 mm |
| **Peak power** | 240 W (GB10 SoC TDP 140 W) | ~228 W |

> **Gaming-relevant difference, tested 2026-09-05:** the ZGX Nano exposes **DisplayPort 1.4a**
> over USB-C alt mode; the DGX Spark's only video-out used here was HDMI 2.1a. This rig runs on
> the USB-C DP path already (`xrandr` shows the sole connected output as `USB-C-2`). **It did not
> lift the ceiling: 5120×1440 still tops out at 120 Hz** — DP 1.4a lacks the bandwidth for
> 5120×1440 @ 240 Hz without DSC, and NVIDIA's Linux driver does not implement DSC. Same limit on
> both video-outs, same reason. See *Display Notes* in [`dgx/COMPATIBILITY.md`](dgx/COMPATIBILITY.md#display-notes).

## DGX Spark: a fixed platform

Every DGX Spark is the same machine. Vendors differ; the silicon does not.

| | |
|---|---|
| SoC | **NVIDIA GB10** Grace-Blackwell, always |
| CPU | 20 ARM64 cores — 10 × Cortex-X925 + 10 × Cortex-A725. **No 32-bit ARM support at all** |
| Memory | **128 GB unified** (LPDDR5X), coherent between CPU and GPU (`free -g` shows ~121 GiB) |
| OS | Linux only. **DGX OS**, an Ubuntu base image from the NVIDIA/Canonical partnership — a single vendor for the image |
| Memory bandwidth | **273 GB/s**, fixed — a property of the soldered LPDDR5X configuration |
| GPU detail | 6,144 CUDA cores, 48 RT cores, Vulkan 1.4 |
| Networking | 10 GbE + **ConnectX-7 dual 200GbE QSFP** — present on every unit. See the note below before probing for it |
| Varies | **storage capacity only**, plus case and branding |

Verified on this unit (HP ZGX Nano G1n, 2026-09-08):

```
nvidia-smi         NVIDIA GB10, driver 580.173.02
lscpu              aarch64; 10 x Cortex-X925 + 10 x Cortex-A725 = 20 cores
lsmem              127.9G total online, 1 NUMA node   (free -g says 121 GiB: kernel reserve)
lsblk              nvme0n1  931.5G  (the 1 TB unit — this is the ONLY real variable)
dmi product_family DGX Spark        dmi sys_vendor  HP
```

Cosmetic vendor differences are real but superficial — AGB's NVIDIA-branded units have no
chassis power LED; HP added one to the front of the ZGX. Nice, and irrelevant to any result.

### Networking: the ConnectX-7 is present but does not enumerate — do not re-probe

**Every DGX Spark, including the HP ZGX Nano G1n, has ConnectX-7 dual 200GbE QSFP networking.**
It is simply **inactive**, and it is not reachable by any obvious probe path. Networking is NOT a
vendor variable.

The full spec matrix — both units side by side, including this line — has been in **`README.md`
(the "System Info" section, the `Wired net` row)** since commit `8d0480c`:

```
| Wired net | 10 GbE RJ-45 + ConnectX-7 dual QSFP (200 Gbps)
           | Realtek RTL8127-CG 10 GbE + ConnectX-7 dual 200GbE QSFP112 |
```

The naive probes look like a flat contradiction and are not:

```
lspci                  -> NVMe, Realtek 10ec:8127, MediaTek MT7925, GPU, NVIDIA bridges.
                          NOTHING from vendor 15b3.
/sys/class/infiniband  -> does not exist
lsmod                  -> mlx5_core, mlx5_ib, mlxfw, ib_core, ib_uverbs ALL LOADED
```

Drivers loaded with no visible device reads like "this variant omits the NIC". It is not that. An
inactive device that never enumerates on PCI produces exactly this picture.

> **Do not re-derive the ConnectX story from `lspci`, `lsmod` or `/sys/class/infiniband`.** The
> absence is expected and means nothing. If you actually need the device, ask AGB for the probe
> path rather than rediscovering that the obvious ones do not work.

**How this went wrong, twice.** Two agents have now run this investigation and reached the same
dead end. The second was me, on 2026-09-08: I ran `lspci`, saw no `15b3`, and wrote it up as an
"open discrepancy" contradicting AGB's account — **without reading `README.md`, which had the
answer in a spec table the whole time.** CLAUDE.md's first instruction is to read the README. The
failure was not the probe; it was preferring a fresh measurement over the log this project exists
to maintain. When a stated fact seems to conflict with a quick probe, **read the log before
doubting the human** — the probe is the thing more likely to be incomplete.

It has no bearing on any gaming result.

## RTX Spark: NOT a fixed platform (measured 2026-12-01)

The RTX Spark is a different machine class, not a third DGX Spark:
- It runs **Windows 11**, not DGX OS.
- x86 code runs under **Microsoft Prism**, not FEX/Box64 under Wine/Proton.
- RAM, the GPU memory split, power envelope and possibly the GPU bin **vary by unit and by
  setting**.

So every performance or compatibility result from it must carry the values below. **None of
the DGX translator findings transfer by default.** What does is in
`notes/2026-12-01-rtx-spark-day1.md`.

Measured on AGB's unit, a **Microsoft Surface Laptop Ultra**. Read via CIM
(`Win32_ComputerSystem`, `Win32_OperatingSystem`, `Win32_Processor`, `Win32_VideoController`)
and the registry; nothing here comes from a review.

| | Value | Variable? |
|---|---|---|
| Platform detect | `Win32_ComputerSystem.SystemFamily` = `Surface` (Model `Microsoft Surface Laptop Ultra`) | per vendor |
| GPU | PCI `VEN_10DE&DEV_2E03&SUBSYS_01091414&REV_A1`, "NVIDIA RTX Spark N1X (6144-core Blackwell RTX GPU)". This settles 6144 vs 5120 cores **for this unit** | possibly per SKU (2E03 vs 2E06) |
| DGX Spark GPU, for comparison | `10de:2E12` (GB10). A different device ID: the two are at least not the same SKU | — |
| Driver | 32.0.16.2147. OpenGL reports `4.6.0 NVIDIA 621.47` | yes |
| OS | Windows 11 Pro **26H1**, build **28000.3620**, ARM64 | yes |
| CPU | `NVIDIA RTX Spark N1X`, 20 cores / 20 logical processors (no SMT) | — |
| Memory | **128.0 GB installed, split 64/64** (measured 2026-12-01). Installed: `Win32_PhysicalMemory` = 128.0 GB in one module. System: `TotalPhysicalMemory` = 63.98 GB. GPU: `nvidia-smi` `memory.total` = 64,000 MiB, and the display-driver registry key `HardwareInformation.qwMemorySize` = 62.5 GiB (the same 64,000 MiB). Two independent reads of the GPU side, plus the installed total, so this is no longer an inference | **yes** (split adjustable in the NVIDIA app: record it with every perf result, e.g. `nvidia-smi --query-gpu=memory.total --format=csv`) |
| Power | Balanced plan, on AC | **yes**: record with every perf result |
| Storage | SK hynix `HFS001TFM9X189N`, 1 TB NVMe, firmware `61002A50`; 953 GB `C:` | per unit |
| x86 translator | Prism, with **per-exe settings** (`tools/Windows-on-ARM-Tools/prism-flags/Set-PrismFlags.ps1`) | **yes**: record the exe's `Layers` value with every result |

### Full hardware inventory (2026-12-03)

The table above covers what a performance result must record. On 2026-12-03 the whole machine was
enumerated: CIM, `Get-PnpDevice` (317 present devices), the panel's EDID and the ACPI tables, all
read without elevation. Evidence, with serials, MACs and paired-device names stripped:
`evidence/2026-12-03-rtx-hardware-inventory/`.

| | Value |
|---|---|
| Firmware | UEFI `8.29.0` (2026-10-26), EDK II based, SMBIOS 3.8. SKU `Surface_Laptop_Ultra_2115` |
| CPU detail | `MaxClockSpeed` 4,004 MHz; L2 25 MB, L3 24 MB (CIM). Core types still unmeasured |
| Memory detail | One SK hynix package, 128 GB, **9,400 MT/s** (SMBIOS type 0x23, the LPDDR5 family). That confirms the speed half of the "LPDDR5X-9400" review figure; bandwidth is still unmeasured |
| Display | LG Display `LGD07CD` (`LP150UD1`), 15.0", 32 x 21 cm, "Surface Calibrated Panel". EDID range limits **24–120 Hz**, so the panel is capable of VRR. Whether G-SYNC/VRR is **on** has not been checked. Windows runs it at 3270x2180 @ 119 Hz |
| NPU | `ACPI\NVDA200A`, "NVIDIA NPU", enumerated as a second display-class adapter on the same driver (32.0.16.2147) |
| USB-C | **3 ports, all USB4** (2 left; 1 right, which is also the magnetic charger port, "Magnetic Connect"). See below |
| USB-A | 1 port, on a separate plain USB 3 controller (`USB5`), not USB4 |
| Wi-Fi / BT | MediaTek MT7925, Wi-Fi 7 (PCIe `14C3:7925`); MediaTek Bluetooth (`USB\VID_13D3&PID_3609`) |
| Card reader | Realtek `10EC:525A` (PCIe) |
| Cameras | Front RGB (`OVTI02C1`), front IR for Windows Hello (`SMO55F1`); the ISP is NVIDIA's own (`ACPI\NVDA28xx`) |
| Audio | NVIDIA SoundWire controller (`NVDA9100`), HiFi DSPs, SoundWire speakers and microphones; NVIDIA HDA for display audio |
| Security | Microsoft Pluton (`ACPI\NVDA8601`) |
| Battery | SMP cells; designed 89,290 mWh, full charge 98,950 mWh on 2026-12-03 |
| Not hardware | Two 512 MB file-backed virtual disks mounted as `S:` and `R:`, and Hyper-V adapters. They are not part of the machine |

**USB4, and why "Thunderbolt" is not settled.** Measured, not taken from a spec sheet:
- Three USB4 host routers, `ACPI\NVDA8100\0–2` (vendor NVDA, product 8100), part of NVIDIA's chip
  and driven by Microsoft's in-box USB4 stack. No Intel controller, no Thunderbolt device or service.
- The ACPI tables give each USB-C port its own PCIe root port (`PCIB/PCIC/PCID.RP0`, `10DE:22CF`)
  carrying `usb4-host-interface`. That is how firmware declares **PCIe tunnelling**, which eGPU
  enclosures and PCIe docks need. Kernel DMA remapping is supported on them. Wired in, but not yet
  exercised with a device.
- The firmware describes a fourth port (`UBF3` / `USB4_Left_P1`) that never enumerates. It has no
  connector entry (`_UPC`), so it is an unused slot. The firmware's Left/Right labels do **not**
  match the chassis, so which physical port is which router is unmapped.
- **Open:** Thunderbolt 3 device compatibility (optional for a USB4 host; it lives in router config
  space, which user mode cannot read) and the link rate. Microsoft and reviews say 40 Gbps;
  unmeasured here. The test is to plug in a Thunderbolt 3 device made before USB4.
- "Thunderbolt 4/5" is an Intel certification and not something the hardware can report.

Third-party figures that remain **unverified** here:
- 10 performance + 10 efficiency cores (StorageReview)
- ~300 GB/s theoretical, ~122 GB/s STREAM Triad (the 9,400 MT/s speed is now confirmed by SMBIOS)
- the 45–80 W shared envelope
- StorageReview's hard power-offs under sustained all-core load. Check Event Viewer for
  Kernel-Power 41 before blaming a game for a "crash".

## Target priority for the launcher (AGB, 2026-09-08)

**The DGX Spark is the primary and only committed target.** RTX Spark is a *nice-to-have* —
same core platform, and NVIDIA bills it as "game ready", so it is worth not painting into a
corner, but it is not worth paying for upfront.

The practical rule that follows: **do not buy portability with abstraction you cannot yet
test.** A platform-abstraction layer written speculatively against hardware nobody has, for an
emulator (Prism) whose behaviour is unmeasured, is the kind of design that ages badly and slows
the thing that actually matters today. Instead:

- Pick a toolkit and a database that *can* run on Windows/ARM64, and confirm that at selection
  time. That is a one-off check, not an ongoing tax.
- Keep the seams honest and cheap: host-class as a data-model dimension (it costs one column),
  and platform-specific logic behind ordinary function boundaries rather than a framework.
- Ship the DGX Spark experience first and completely. A launcher that is excellent on the
  platform that exists beats one that is mediocre on two, one of which is hypothetical.

## Consequences for the Spark Game Launcher

- **Host profile must be a first-class dimension of the data model.** On DGX Spark it collapses
  to a constant, which is a pleasant special case — not a reason to omit the dimension.
- A game profile's **runtime/thunk section is host-class-specific** and must be keyed by host
  class (`dgx-spark-linux`, `rtx-spark-windows`, …), while identity, binary facts and most
  workarounds are shared.
- Detect the platform from DMI `product_family`, never from the vendor string.
- On RTX Spark, **core count and memory become real variables** and a performance result must
  record them. On DGX Spark they are constants and need recording only for provenance.
