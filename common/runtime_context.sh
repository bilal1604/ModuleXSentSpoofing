#!/system/bin/sh
# XSent runtime contract: one place owns API/backend detection.

XSENT_CONFIG_DIR="${XSENT_CONFIG_DIR:-/data/adb/xsent-spoof}"
XSENT_SDK="$(getprop ro.build.version.sdk 2>/dev/null)"

xsent_api_lane() {
    case "$XSENT_SDK" in
        ''|*[!0-9]*) echo legacy ;;
        0|1|2|3|4|5|6|7|8|9|10|11|12|13|14|15|16|17|18|19|20|21|22|23|24|25|26|27|28|29|30|31|32) echo legacy ;;
        *) echo modern ;;
    esac
}

xsent_framework_active() {
    _found=0
    for _dir in /data/adb/modules/xsent /data/adb/modules/zygisk_xsent; do
        if [ -d "$_dir" ] && [ -f "$_dir/module.prop" ] && [ ! -e "$_dir/disable" ]; then
            _found=1
            break
        fi
    done
    [ "$_found" -eq 1 ] || return 1
    pidof xsentd >/dev/null 2>&1 || pgrep -x xsentd >/dev/null 2>&1
}

xsent_backend_lane() {
    if xsent_framework_active; then
        echo xsent
    else
        echo xposed
    fi
}

xsent_publish_context() {
    resetprop -n persist.sys.xsent.runtime.backend "$(xsent_backend_lane)" 2>/dev/null || true
    resetprop -n persist.sys.xsent.runtime.api_lane "$(xsent_api_lane)" 2>/dev/null || true
    resetprop -n persist.sys.xsent.runtime.sdk "$XSENT_SDK" 2>/dev/null || true
}
