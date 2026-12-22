#!/system/bin/sh
# XSent Framework / Modern / Sync System entry.
MODDIR="${MODDIR:-$(cd "$(dirname "$0")/../../.." && pwd)}"
exec sh "$MODDIR/runtime/execute_mode.sh" xsent modern system
