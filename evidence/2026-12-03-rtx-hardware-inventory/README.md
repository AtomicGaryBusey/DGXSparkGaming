# RTX Spark hardware inventory, 2026-12-03

Read-only and non-elevated, on AGB's Surface Laptop Ultra. Summarised in
`docs/SPARK-PLATFORM.md` (RTX Spark → Full hardware inventory).

- `*.json`: CIM / Storage / NetAdapter / PnP reads, from `hw-inventory.ps1` (kept in the session
  scratchpad). Properties matching Serial/UUID/MAC/computer/user names are dropped at collection.
  PnP InstanceIds are replaced by the first HardwareID. Paired Bluetooth devices and print queues
  lose their names.
- Scrubbed after collection: time-based UUID node fields in audio endpoint IDs (they embed a MAC)
  and the GPU's device-instance suffix.
- `monitors.json`, `monitor-modes.json`, `tpm.json` are `null`. WmiMonitorID returned nothing and the
  TPM class needs elevation. The panel was read from the registry EDID instead: `panel-edid.txt`.
- `nvidia-smi-q.txt`: `nvidia-smi -q` with Serial/UUID lines removed.
- `usb4-thunderbolt.txt`: the USB4 analysis. PnP, ACPI `_DSD` owners (`acpi_where.py`) and `_UPC`
  connector types (`acpi_upc_pld.py`), read from the ACPI tables Windows exposes at
  `HKLM\HARDWARE\ACPI`. The raw AML tables are not committed.
