#!/system/bin/sh
# Xposed API 93 / Legacy / Sync Fast entry.
MODDIR="${MODDIR:-$(cd "$(dirname "$0")/../../.." && pwd)}"
exec sh "$MODDIR/runtime/execute_mode.sh" xposed legacy fast
