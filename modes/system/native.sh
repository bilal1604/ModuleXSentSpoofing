#!/system/bin/sh
# Sync System mode: native/global-safe identity + XSent scoped injection.

MODDIR="${MODDIR:-$(cd "$(dirname "$0")/../.." && pwd)}"
export XSENT_RUNTIME_BACKEND="${XSENT_RUNTIME_BACKEND:-$(getprop persist.sys.xsent.runtime.backend 2>/dev/null)}"
export XSENT_RUNTIME_MODE=system
exec sh "$MODDIR/scripts/apply_runtime.sh"
