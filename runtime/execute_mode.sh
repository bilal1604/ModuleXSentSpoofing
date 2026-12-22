#!/system/bin/sh
# Contract executor. Backend adapters call this; mode mechanics stay shared.

MODDIR="${MODDIR:-$(cd "$(dirname "$0")/.." && pwd)}"
. "$MODDIR/common/contract.sh" || exit 1

xsent_set_contract "$1" "$2" "$3" || exit 2
case "$3" in
    fast) exec sh "$MODDIR/modes/fast/ram.sh" ;;
    system) exec sh "$MODDIR/modes/system/native.sh" ;;
    *) exit 2 ;;
esac
