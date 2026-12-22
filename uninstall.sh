#!/system/bin/sh

# Remove the XSent companion app and configuration together with XSent Spoof.
# Module managers (Magisk, KernelSU, APatch) invoke this script when the module is removed.
# If invoked before Package Manager is ready (e.g. recovery), a one-shot worker completes uninstall on boot.

PACKAGE_NAME="io.xsent.spoof"
TASK_FILE="/data/local/tmp/xsent-uninstall-on-boot.sh"
LOG_FILE="/data/local/tmp/xsent_apk_uninstall.log"

uninstall_xsent() {
    pm path "$PACKAGE_NAME" >/dev/null 2>&1 || return 0
    pm uninstall --user 0 "$PACKAGE_NAME" >/dev/null 2>&1 || \
        pm uninstall "$PACKAGE_NAME" >/dev/null 2>&1
}

clean_data() {
    CONFIG_DIR="/data/adb/xsent-spoof"
    if [ -d "$CONFIG_DIR" ]; then
        find "$CONFIG_DIR" -mindepth 1 -delete 2>/dev/null || true
        rmdir "$CONFIG_DIR" 2>/dev/null || true
    fi
    LEGACY_CONFIG_DIR="/data/adb/ModuleXSent"
    if [ -d "$LEGACY_CONFIG_DIR" ]; then
        find "$LEGACY_CONFIG_DIR" -mindepth 1 -delete 2>/dev/null || true
        rmdir "$LEGACY_CONFIG_DIR" 2>/dev/null || true
    fi
    LEGACY_MODULE_DIR="/data/adb/modules/ModuleXSent"
    if [ -d "$LEGACY_MODULE_DIR" ] && [ ! -f "$LEGACY_MODULE_DIR/module.prop" ]; then
        find "$LEGACY_MODULE_DIR" -mindepth 1 -delete 2>/dev/null || true
        rmdir "$LEGACY_MODULE_DIR" 2>/dev/null || true
    fi
    OLD_MODULE_DIR="/data/adb/modules/xsent"
    if [ -d "$OLD_MODULE_DIR" ] && [ ! -f "$OLD_MODULE_DIR/module.prop" ]; then
        find "$OLD_MODULE_DIR" -mindepth 1 -delete 2>/dev/null || true
        rmdir "$OLD_MODULE_DIR" 2>/dev/null || true
    fi
    rm -f /data/local/tmp/xsent_runtime.prop /data/local/tmp/XSent_runtime.prop /data/system/xsent_runtime.prop 2>/dev/null || true
    rm -f /data/local/tmp/xsent_targets.list /data/local/tmp/xsent_hide.list /data/local/tmp/xsent_protected.list 2>/dev/null || true
    rm -f /data/local/tmp/module_runtime_com_xsent.apk 2>/dev/null || true
    # XSent Framework stages provider APKs under this name. Remove the
    # XSent-Spoof copy and its published scope lists so the Framework cannot
    # retain this module after it has been uninstalled.
    rm -f /data/local/tmp/module_runtime_io_xsent_spoof.apk /data/local/tmp/.art_cache/ext_pkg_1514187064.apk 2>/dev/null || true
    rm -f /data/local/tmp/spoof_targets.list /data/local/tmp/spoof_hide.list /data/local/tmp/xsent_spoof_targets.list 2>/dev/null || true
    rm -f /data/local/tmp/xsent*.apk 2>/dev/null || true
    rm -f /data/local/tmp/xsent*.log 2>/dev/null || true
    rm -f /data/local/tmp/xsent-module-install.apk 2>/dev/null || true
    if [ -f /dev/xsent_thermal_guard.pid ]; then
        kill "$(cat /dev/xsent_thermal_guard.pid 2>/dev/null)" 2>/dev/null || true
    fi
    rm -f /dev/xsent_thermal_guard.pid /dev/xsent_thermal_guard.log /data/adb/service.d/99_xsent_thermal_guard.sh 2>/dev/null || true
    if command -v resetprop >/dev/null 2>&1; then
        # The manager historically published both persist.sys.xsent.* and
        # persist.sys.xsent.*. Remove every case variant on uninstall.
        (getprop 2>/dev/null; resetprop 2>/dev/null) | awk '
            /^\[persist\.sys\.[^]]+\]:/ {
                key = $0
                sub(/^\[/, "", key)
                sub(/\].*$/, "", key)
                lower = tolower(key)
                if (lower ~ /^persist\.sys\.xsent\./) print key
            }
        ' | sort -u | while IFS= read -r prop; do
            [ -n "$prop" ] && resetprop --delete "$prop" 2>/dev/null || true
        done
    fi
    for registry in /data/adb/xsent/modules.list /data/adb/xsent/modules.registry /data/local/tmp/xsent_modules.list /data/local/tmp/xsent/manager/files/xsent_modules.list; do
        [ -f "$registry" ] || continue
        sed '/^io\.xsent\.spoof|/d' "$registry" > "$registry.xsent-remove" 2>/dev/null && \
            mv -f "$registry.xsent-remove" "$registry"
    done
}

clean_data

if command -v pm >/dev/null 2>&1 && pm path android >/dev/null 2>&1; then
    uninstall_xsent
    exit $?
fi

cat > "$TASK_FILE" <<'XSENT_UNINSTALL_EOF'
#!/system/bin/sh
PACKAGE_NAME="io.xsent.spoof"
LOG_FILE="/data/local/tmp/xsent_apk_uninstall.log"

i=0
while [ "$i" -lt 300 ]; do
    if [ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ] && \
        command -v pm >/dev/null 2>&1 && pm path android >/dev/null 2>&1; then
        if pm path "$PACKAGE_NAME" >/dev/null 2>&1; then
            pm uninstall --user 0 "$PACKAGE_NAME" >> "$LOG_FILE" 2>&1 || \
                pm uninstall "$PACKAGE_NAME" >> "$LOG_FILE" 2>&1
        fi
        rm -f "$0" 2>/dev/null || true
        exit 0
    fi
    sleep 1
    i=$((i + 1))
done
printf '%s\n' "XSent uninstall timed out while waiting for Package Manager" >> "$LOG_FILE" 2>/dev/null || true
rm -f "$0" 2>/dev/null || true
exit 1
XSENT_UNINSTALL_EOF

chmod 0700 "$TASK_FILE" 2>/dev/null || exit 1
if command -v nohup >/dev/null 2>&1; then
    nohup /system/bin/sh "$TASK_FILE" >> "$LOG_FILE" 2>&1 </dev/null &
else
    /system/bin/sh "$TASK_FILE" >> "$LOG_FILE" 2>&1 </dev/null &
fi
exit 0
