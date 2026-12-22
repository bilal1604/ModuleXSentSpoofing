#!/system/bin/sh
# libxposed API 100+ / Modern / Sync Fast entry.
MODDIR="${MODDIR:-$(cd "$(dirname "$0")/../../.." && pwd)}"
exec sh "$MODDIR/runtime/execute_mode.sh" xposed modern fast
