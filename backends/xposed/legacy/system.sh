#!/system/bin/sh
# Xposed API 93 / Legacy / Sync System entry.
MODDIR="${MODDIR:-$(cd "$(dirname "$0")/../../.." && pwd)}"
exec sh "$MODDIR/runtime/execute_mode.sh" xposed legacy system
