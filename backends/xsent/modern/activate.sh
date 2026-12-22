#!/system/bin/sh
# XSent Framework modern lane: Android API >= 30 / native scoped injection.

. "${MODDIR:-${0%/*}/../../../../}/common/runtime_context.sh"
. "${MODDIR:-${0%/*}/../../../../}/common/scope.sh"

resetprop -n persist.sys.xsent.runtime.backend xsent 2>/dev/null || true
resetprop -n persist.sys.xsent.runtime.api_lane modern 2>/dev/null || true
xsent_publish_scope "${XSENT_CONFIG_DIR}/target.txt"
