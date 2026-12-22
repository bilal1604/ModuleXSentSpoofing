# Runtime modes

The backend lane (`backends/xsent` or `backends/xposed`) and the runtime mode
are independent axes:

```text
backend: xsent/xposed  ×  api: legacy/modern  ×  mode: fast/system
```

## Fast Sync

`modes/fast/ram.sh` publishes only the private `persist.sys.xsent.*` snapshot,
target scope and runtime markers. The companion hook/native framework exposes
that snapshot to selected processes. It does not rewrite global `ro.*`, the
framework SSAID database, or live modem properties.

## System Sync

`modes/system/native.sh` enables the post-boot native/system path. It applies
the safe global identity surface, then runs scoped injection and the delayed
telephony compatibility bridge. The dangerous HAL/SDK/TEE surfaces remain
physical to avoid bootloops.
