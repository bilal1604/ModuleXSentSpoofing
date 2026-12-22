#!/system/bin/sh

case "$0" in
    /*) SCRIPT_PATH="$0" ;;
    *) SCRIPT_PATH="$(pwd)/$0" ;;
esac
MODDIR="${SCRIPT_PATH%/*}"
CONFIG_DIR="/data/adb/xsent-spoof"
CONFIG_PROP_FILE="$CONFIG_DIR/system.prop"
TARGET_FILE="$CONFIG_DIR/target.txt"

type ui_print >/dev/null 2>&1 || ui_print() {
    echo "$*"
}

do_uninstall() {
    ui_print "========================================="
    ui_print "       XSent Spoof - UNINSTALLATION      "
    ui_print "========================================="
    
    PACKAGE_NAME="io.xsent.spoof"
    if command -v pm >/dev/null 2>&1; then
        ui_print "[-] Uninstalling companion app ($PACKAGE_NAME)..."
        pm uninstall --user 0 "$PACKAGE_NAME" >/dev/null 2>&1 || pm uninstall "$PACKAGE_NAME" >/dev/null 2>&1
    fi
    
    ui_print "[-] Cleaning runtime and cache files..."
    rm -f /data/local/tmp/xsent_runtime.prop /data/local/tmp/XSent_runtime.prop /data/system/xsent_runtime.prop 2>/dev/null || true
    rm -f /data/local/tmp/xsent_targets.list /data/local/tmp/xsent_hide.list /data/local/tmp/xsent_protected.list 2>/dev/null || true
    rm -f /data/local/tmp/spoof_targets.list /data/local/tmp/spoof_hide.list /data/local/tmp/xsent_spoof_targets.list 2>/dev/null || true
    rm -f /data/local/tmp/module_runtime_com_xsent.apk /data/local/tmp/module_runtime_io_xsent_spoof.apk /data/local/tmp/.art_cache/ext_pkg_1514187064.apk 2>/dev/null || true
    rm -f /data/local/tmp/xsent*.apk 2>/dev/null || true
    rm -f /data/local/tmp/xsent*.log 2>/dev/null || true
    rm -f /data/local/tmp/xsent-uninstall-on-boot.sh 2>/dev/null || true
    rm -f /data/local/tmp/xsent-module-install.apk 2>/dev/null || true
    for registry in /data/adb/xsent/modules.list /data/adb/xsent/modules.registry /data/local/tmp/xsent_modules.list /data/local/tmp/xsent/manager/files/xsent_modules.list; do
        [ -f "$registry" ] || continue
        sed '/^io\.xsent\.spoof|/d' "$registry" > "$registry.xsent-remove" 2>/dev/null && \
            mv -f "$registry.xsent-remove" "$registry" 2>/dev/null || rm -f "$registry.xsent-remove" 2>/dev/null || true
    done
    
    ui_print "[-] Removing configuration directories..."
    rm -rf "/data/adb/xsent-spoof" 2>/dev/null || true
    rm -rf "/data/adb/ModuleXSent" 2>/dev/null || true
    
    if command -v resetprop >/dev/null 2>&1; then
        ui_print "[-] Resetting persistent properties..."
        (getprop 2>/dev/null; resetprop 2>/dev/null) | sed -n 's/^\[\(persist\.sys\.xsent\.[^]]*\)\]:.*/\1/p' | sort -u | while IFS= read -r prop; do
            [ -n "$prop" ] && resetprop --delete "$prop" 2>/dev/null || true
        done
    fi
    
    ui_print "[-] Marking module for removal..."
    touch "$MODDIR/remove" 2>/dev/null || true
    touch "$MODDIR/disable" 2>/dev/null || true
    touch "/data/adb/modules/xsent-spoof/remove" 2>/dev/null || true
    touch "/data/adb/modules/xsent-spoof/disable" 2>/dev/null || true
    rm -rf "/data/adb/modules/ModuleXSent" "/data/adb/ModuleXSent" 2>/dev/null || true
    [ -d "/data/adb/modules/xsent" ] && [ ! -f "/data/adb/modules/xsent/module.prop" ] && rm -rf "/data/adb/modules/xsent" 2>/dev/null || true
    
    ui_print "[✓] Companion app uninstalled."
    ui_print "[✓] Configuration & properties wiped."
    ui_print "[✓] Module marked for removal."
    ui_print "[!] Please reboot device to finalize module removal."
    ui_print "========================================="
}

# 1. Handle command line arguments
case "${1:-}" in
    --uninstall|uninstall|-u|4)
        do_uninstall
        exit 0
        ;;
    --refresh|refresh|-r|2)
        ui_print "[-] Triggering Safe Fast Refresh..."
        if [ -f "$MODDIR/scripts/fast_refresh.sh" ]; then
            chmod 0755 "$MODDIR/scripts/fast_refresh.sh" 2>/dev/null || true
            sh "$MODDIR/scripts/fast_refresh.sh"
        fi
        ui_print "[✓] Safe Fast Refresh completed."
        exit 0
        ;;
    --update-apk|--install-apk|update|install|-i|3)
        ui_print "[-] Installing/updating companion APK..."
        if [ -f "$MODDIR/scripts/install_xsent_apk.sh" ]; then
            chmod 0755 "$MODDIR/scripts/install_xsent_apk.sh" 2>/dev/null || true
            sh "$MODDIR/scripts/install_xsent_apk.sh" --force
        fi
        exit 0
        ;;
esac

ui_print "*****************************************"
ui_print "*          XSent Spoof v1.0             *"
ui_print "*****************************************"
ui_print "Available actions:"
ui_print " [1] Show Profile Details (Default)"
ui_print " [2] Safe Fast Identity Refresh"
ui_print " [3] Re-install / Update Companion APK"
ui_print " [4] UNINSTALL Module & Companion App"
ui_print "*****************************************"
ui_print "Enter choice [1-4] (Auto-selects 1 in 8s):"

USER_CHOICE=""
if [ -t 0 ]; then
    read -t 8 USER_CHOICE 2>/dev/null || USER_CHOICE=""
fi

case "$USER_CHOICE" in
    4|[uU]|[uU][nN][iI][nN][sS][tT][aA][lL][lL])
        do_uninstall
        exit 0
        ;;
    2|[rR]|[rR][eE][fF][rR][eE][sS][hH])
        ui_print "[-] Triggering Safe Fast Refresh..."
        if [ -f "$MODDIR/scripts/fast_refresh.sh" ]; then
            chmod 0755 "$MODDIR/scripts/fast_refresh.sh" 2>/dev/null || true
            sh "$MODDIR/scripts/fast_refresh.sh"
        fi
        ui_print "[✓] Safe Fast Refresh completed."
        exit 0
        ;;
    3|[uU][pP][dD][aA][tT][eE])
        ui_print "[-] Installing/updating companion APK..."
        if [ -f "$MODDIR/scripts/install_xsent_apk.sh" ]; then
            chmod 0755 "$MODDIR/scripts/install_xsent_apk.sh" 2>/dev/null || true
            sh "$MODDIR/scripts/install_xsent_apk.sh" --force
        fi
        exit 0
        ;;
    *)
        # Default: Show Status and Details
        ;;
esac

read_config_prop() {
    key="$1"
    grep "^${key}=" "$CONFIG_PROP_FILE" 2>/dev/null | tail -n 1 | cut -d= -f2-
}

AUTH_GUARD="$MODDIR/scripts/auth_guard.sh"
if [ -r "$AUTH_GUARD" ]; then
    . "$AUTH_GUARD"
    if ! xsent_require_auth "$CONFIG_DIR" "$MODDIR"; then
        ui_print "[!] Authorization warning: Token unverified or expired."
        ui_print "[!] Open XSent companion app to verify your license."
    fi
fi

ui_print "Config    : $CONFIG_PROP_FILE"
ui_print "Targets   : $TARGET_FILE"
ui_print "Mode      : Safe global build spoof + XSent Full target-app hooks"
ui_print ""

if [ -f "$TARGET_FILE" ]; then
    ui_print "Target packages:"
    grep -Ev '^[[:space:]]*($|#)' "$TARGET_FILE" 2>/dev/null | while IFS= read -r pkg; do
        ui_print " - $pkg"
    done
else
    ui_print "Target packages: none"
fi

ui_print ""
ui_print "IMEI 1    : $(read_config_prop persist.sys.xsent.identity.imei1)"
ui_print "IMEI 2    : $(read_config_prop persist.sys.xsent.identity.imei2)"
ui_print "IMEI flag : $(read_config_prop persist.sys.xsent.spoof_imei)"
ui_print "GSF ID    : $(read_config_prop persist.sys.xsent.identity.gsf_id)"
ui_print "WiFi MAC  : $(read_config_prop persist.sys.xsent.identity.wifi_mac)"
ui_print "WiFi SSID : $(read_config_prop persist.sys.xsent.identity.wifi_ssid)"
ui_print "WiFi BSSID: $(read_config_prop persist.sys.xsent.identity.wifi_bssid)"
ui_print "BT MAC    : $(read_config_prop persist.sys.xsent.identity.bt_mac)"
ui_print "Nearby BT : $(read_config_prop persist.sys.xsent.identity.nearby_bt_name)"
ui_print "Ad ID     : $(read_config_prop persist.sys.xsent.identity.advertising_id)"
ui_print "AppSet ID : $(read_config_prop persist.sys.xsent.identity.app_set_id)"
ui_print "Widevine  : $(read_config_prop persist.sys.xsent.identity.widevine_id)"
ui_print "UserAgent : $(read_config_prop persist.sys.xsent.identity.user_agent)"
ui_print "Keyboard  : $(read_config_prop persist.sys.xsent.identity.virtual_default_ime)"
ui_print "Timezone  : $(read_config_prop persist.sys.xsent.identity.timezone_id)"
ui_print "SIM       : $(read_config_prop persist.sys.xsent.identity.sim_operator_name) / $(read_config_prop persist.sys.xsent.identity.phone_number)"
ui_print ""
ui_print "Apply a profile from the XSent app, then reboot for a full synchronization."
