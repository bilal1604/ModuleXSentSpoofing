# Identity

This folder owns the device identity surface: brand, manufacturer, model,
product/device/board, build/fingerprint, marketing name, serial, bootloader
and safe SoC labels.

- `device.sh` — product/build/fingerprint identity and ROM leak cleanup.
- `hardware.sh` — bootloader/baseband labels and hardware-safe boundaries.

Do not put Android ID, GAID, GSF ID, MAC, IMEI or SIM logic here.
