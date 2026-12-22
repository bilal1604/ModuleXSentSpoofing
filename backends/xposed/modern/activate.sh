#!/system/bin/sh
# Modern libxposed lane. The API-100+ entry is in the companion APK.

. "${MODDIR:-${0%/*}/../../../../}/common/runtime_context.sh"
. "${MODDIR:-${0%/*}/../../../../}/common/scope.sh"

resetprop -n persist.sys.xsent.runtime.backend xposed 2>/dev/null || true
resetprop -n persist.sys.xsent.runtime.api_lane modern 2>/dev/null || true
resetprop -n persist.sys.xsent.runtime.xposed_api 100 2>/dev/null || true
xsent_publish_scope "${XSENT_CONFIG_DIR}/target.txt"
