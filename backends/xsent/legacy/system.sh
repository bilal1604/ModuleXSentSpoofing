#!/system/bin/sh
# XSent Framework / Legacy / Sync System entry.
MODDIR="${MODDIR:-$(cd "$(dirname "$0")/../../.." && pwd)}"
exec sh "$MODDIR/runtime/execute_mode.sh" xsent legacy system
