#!/system/bin/sh
# Sync Fast mode: RAM/private XSent namespace only.
# No global ro.*, SSAID database, or live RIL/modem writes.

MODDIR="${MODDIR:-$(cd "$(dirname "$0")/../.." && pwd)}"
export XSENT_RUNTIME_BACKEND="${XSENT_RUNTIME_BACKEND:-$(getprop persist.sys.xsent.runtime.backend 2>/dev/null)}"
export XSENT_RUNTIME_MODE=fast
exec sh "$MODDIR/scripts/apply_runtime.sh"
