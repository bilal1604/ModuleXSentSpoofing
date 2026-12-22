#!/system/bin/sh
# XSent Spoof Runtime Endpoint - compatibility entry point for Fast Sync.

export PATH="/data/adb/ksu/bin:/data/adb/ap/bin:/data/adb/magisk:/data/adb/mksu/bin:/data/adb/sukisu/bin:/data/adb/ksud:/data/adb/bin:/sbin:/debug_ramdisk:/system_ext/bin:/system_ext/xbin:/product/bin:/product/xbin:/system/bin:/system/xbin:/vendor/bin:$PATH"

MODDIR="$(cd "$(dirname "$0")/.." && pwd)"

# Fast Sync used to maintain a reduced SoC-only publisher here.  That created
# an ordering bug: a user had to run System Sync before Fast Sync to make the
# complete profile coherent.  Delegate to the one authoritative publisher so
# either button applies the same complete snapshot in one pass.
[ -f "$MODDIR/scripts/apply_runtime.sh" ] || exit 1
# Delegate to the single authoritative publisher. Do NOT use `exec`: the caller
# (fast_refresh.sh) still needs to tear down target processes afterwards, and
# `exec` also made every line previously kept in this file unreachable.
. "$MODDIR/runtime/dispatch.sh"
if [ "$(getprop persist.sys.xsent.system_sync_mode 2>/dev/null | tr '[:upper:]' '[:lower:]')" = "on" ]; then
    xsent_dispatch_mode system
else
    xsent_dispatch_mode fast
fi
STATUS=$?
[ "$STATUS" -eq 0 ] || exit "$STATUS"

exit 0
