# Identifiers

This folder owns application/device identifiers that are not the device model:

- `device_ids.sh` — Android ID, GAID, GSF ID, Wi-Fi MAC and Bluetooth MAC.

The public function is `apply_device_identifiers`. It publishes the values to
the XSent namespace; it does not rewrite the framework-owned SSAID database.

IMEI, MEID, IMSI and SIM state stay in `telephony/` because they interact with
the modem and must be applied only through the post-boot telephony policy.
