# War Thunder's native Linux build ships no DLSS 5 NR library (2026-12-02)

**Question:** does the Linux build carry an official NR integration that could run on the DGX
Spark with nothing injected?

**Answer: no.** Depot 236393 (Linux only), manifest 6810782055090511805, fetched with SteamCMD on
AGB's own account: 24 files, 242 MB. Nothing was run.

- [`files.txt`](files.txt): every file. The only NVIDIA libraries are
  `libnvidia-ngx-dlss.so.310.5.3` (Super Resolution) and `libnvidia-ngx-dlssd.so.310.5.3` (Ray
  Reconstruction). There is no `dlssnr` file of any name, loose or inside the two zips, and no
  Streamline library.
- [`ngx-libs.txt`](ngx-libs.txt): both are x86-64 ELF shared objects with NVIDIA's own build path
  (`/dvs/p4/build/.../NGX/snippets/rel_310_5/`), and neither contains the string `dlssnr`. They are
  version 310.5.3; the Windows build ships 310.9.16.
- [`aces-strings.txt`](aces-strings.txt): the Linux game binary does contain the engine's NR code
  names (`executeStreamlineDlssNR`, `is_dlss_nr_supported`, `neuralRendering`). That is shared
  engine source compiled in. Without an NR library to load, it cannot run.

**What this means:** on Linux the game offers DLSS upscaling natively (Vulkan, x86-64, so under
FEX on the DGX Spark) but not NR. It matches what `docs/dgx/DLSS5.md` already records: no NR
snippet exists for Linux in the driver or the public SDK. The injection route under Proton stays
the only one.

**Not tested:** whether the Linux build runs on the DGX Spark at all, and whether its DLSS
upscaling works there. Only this one depot was fetched; the 90 GB of shared game content was not.
