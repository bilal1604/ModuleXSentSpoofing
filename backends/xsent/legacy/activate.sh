#!/system/bin/sh
# XSent Framework legacy lane: Android API <= 29 / legacy property readers.

XSENT_BACKEND_LANE=xsent
XSENT_API_LANE=legacy
. "${MODDIR:-${0%/*}/../../../../}/common/runtime_context.sh"
. "${MODDIR:-${0%/*}/../../../../}/common/scope.sh"

resetprop -n persist.sys.xsent.runtime.backend xsent 2>/dev/null || true
resetprop -n persist.sys.xsent.runtime.api_lane legacy 2>/dev/null || true
xsent_publish_scope "${XSENT_CONFIG_DIR}/target.txt"
