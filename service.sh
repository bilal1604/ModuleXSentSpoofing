#!/system/bin/sh
# XSent Spoof v1.0 - Master Late Boot Orchestrator (service.sh)

export PATH="/data/adb/ksu/bin:/data/adb/ap/bin:/data/adb/magisk:/data/adb/mksu/bin:/data/adb/sukisu/bin:/data/adb/ksud:/data/adb/bin:/sbin:/debug_ramdisk:/system/bin:/system/xbin:/vendor/bin:$PATH"

MODDIR=${0%/*}
CONFIG_DIR="/data/adb/xsent-spoof"

get_id() {
    resetprop "persist.sys.xsent.identity.$1" 2>/dev/null
}
get_flag() {
    resetprop "persist.sys.xsent.$1" 2>/dev/null
}

clear_previous_identity() {
    resetprop 2>/dev/null | sed -n 's/^\[\(persist\.sys\.[xX][sS][eE][nN][tT]\.[^]]*\)\]:.*/\1/p' | while IFS= read -r KEY; do
        case "$KEY" in
            persist.sys.[xX][sS][eE][nN][tT].identity.physical_*) continue ;;
            persist.sys.[xX][sS][eE][nN][tT].auth.*) continue ;;
        esac
        resetprop --delete "$KEY" 2>/dev/null || true
    done
    resetprop 2>/dev/null | sed -n 's/^\[\(persist\.sys\.sentinel\.[^]]*\)\]:.*/\1/p' | while IFS= read -r KEY; do
        resetprop --delete "$KEY" 2>/dev/null || true
    done
    for KEY in persist.radio.imei persist.radio.imei1 persist.radio.imei2 org.pixelexperience.device; do
        resetprop --delete "$KEY" 2>/dev/null || true
    done
    rm -f /data/local/tmp/modules_config.db /data/local/tmp/module.zip /data/local/tmp/*.bak 2>/dev/null || true
}

load_xsent_props() {
    PROP_FILE="$1"
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in persist.sys.[xX][sS][eE][nN][tT].*=*) ;; *) continue ;; esac
        KEY="${line%%=*}"
        VALUE="${line#*=}"
        resetprop -n "$KEY" "$VALUE" 2>/dev/null || resetprop "$KEY" "$VALUE" 2>/dev/null || true
    done < "$PROP_FILE"
}

# The Framework can only inject a scoped process after it has a live provider
# registry row. Do not rely on the companion UI to create that row: an APK
# update, data clear, or fresh module install previously left the registry
# empty, so DevCheck/Settings ran without the XSent hook.
ensure_framework_registry() {
    command -v pm >/dev/null 2>&1 || return 0
    APK_PATH="$(pm path io.xsent.spoof 2>/dev/null | sed -n 's/^package://p' | grep '/base\.apk$' | head -n 1)"
    [ -f "$APK_PATH" ] || return 0

    SCOPE=""
    # Prefer the module's shipped baseline so a stale persistent config cannot
    # silently drop mandatory Binder callers such as Telecom after an update.
    for TARGETS in "$MODDIR/target.txt" "$CONFIG_DIR/target.txt" "$CONFIG_DIR/user_targets.txt"; do
        [ -r "$TARGETS" ] || continue
        while IFS= read -r PACKAGE || [ -n "$PACKAGE" ]; do
            case "$PACKAGE" in
                ''|\#*|*[!A-Za-z0-9._:@-]*) continue ;;
            esac
            PACKAGE="${PACKAGE%%:*}"
            # One-time compatibility migration for profiles created by older
            # releases. Runtime scope now stores only a role capability.
            case "$PACKAGE" in
                system_server|android) PACKAGE="@role:system" ;;
            esac
            case ",$SCOPE," in
                *,"$PACKAGE",*) ;;
                *) SCOPE="${SCOPE:+$SCOPE,}$PACKAGE" ;;
            esac
        done < "$TARGETS"
    done
    # Critical framework roles are capability tokens, not package names. The
    # XSent runtime resolves this token from its specialization callback.
    if system_sync_enabled; then
        SCOPE="${SCOPE:+$SCOPE,}@role:system"
    fi
    # Retain the installed system readers even when this profile was created
    # by an older module with a narrower target.txt.
    # Built-in verification readers are scoped so Fast Sync can be verified
    # without falling back to Sentinel's risky global radio writes. They are
    # not general target apps and do not expand the user's app scope.
    for PACKAGE in com.android.settings com.android.phone com.android.server.telecom com.android.dialer com.google.android.dialer com.samsung.android.dialer com.miui.dialer com.oplus.dialer flar2.devcheck krypton.tbsafetychecker; do
        case ",$SCOPE," in
            *,"$PACKAGE",*) ;;
            *) SCOPE="${SCOPE:+$SCOPE,}$PACKAGE" ;;
        esac
    done
    [ -n "$SCOPE" ] || return 0

    # Framework maps identity targets from this module-specific list.  Publish
    # exactly the same scope with real newlines, never an escaped `\\n` string.
    printf '%s\n' "$SCOPE" | tr ',' '\n' > /data/local/tmp/spoof_targets.list
    # com.android.phone runs with the radio group. The Binder telephony lane
    # must be able to read this allowlist; root-only permissions make every
    # caller lookup fail and the dialer renders an empty IMEI dialog.
    chown root:radio /data/local/tmp/spoof_targets.list 2>/dev/null || true
    chmod 0640 /data/local/tmp/spoof_targets.list 2>/dev/null || true
    chcon u:object_r:system_file:s0 /data/local/tmp/spoof_targets.list 2>/dev/null || true

    # Keep telecom out of general ART injection; dialer processes use
    # XSent's lightweight client-only TelephonyManager lane for *#06# Fast Sync.
    INJECT_SCOPE="$(printf '%s\n' "$SCOPE" | tr ',' '\n' |
        grep -v -E '^(com\.android\.server\.telecom)$' |
        paste -sd, -)"

    # Stage a world-readable copy of the module APK with a safe SELinux label
    # so standalone injection works immediately after reboot without opening the app.
    STAGED_APK="/data/local/tmp/module_runtime_io_xsent_spoof.apk"
    STAGED_CTX="$(ls -Zd /data/local/tmp/xsent_manager.apk /data/adb/modules/xsent/manager.apk 2>/dev/null | awk 'NR==1 {print $1}')"
    [ -n "$STAGED_CTX" ] || STAGED_CTX="u:object_r:shell_data_file:s0"
    cp -f "$APK_PATH" "${STAGED_APK}.new" 2>/dev/null && \
        chmod 0644 "${STAGED_APK}.new" 2>/dev/null && \
        chcon "$STAGED_CTX" "${STAGED_APK}.new" 2>/dev/null || true
    [ -f "${STAGED_APK}.new" ] && mv -f "${STAGED_APK}.new" "$STAGED_APK" 2>/dev/null || true

    for REGISTRY in /data/local/tmp/xsent/manager/files/xsent_modules.list /data/adb/xsent/modules.list /data/local/tmp/xsent_modules.list /data/adb/xsent/modules.registry; do
        mkdir -p "${REGISTRY%/*}" 2>/dev/null || continue
        MOD_APK="$APK_PATH"
        [ "$REGISTRY" = "/data/local/tmp/xsent_modules.list" ] && [ -f "$STAGED_APK" ] && MOD_APK="$STAGED_APK"
        TMP="${REGISTRY}.xsent-spoof.$$"
        [ -f "$REGISTRY" ] && awk -F'|' '$1 != "io.xsent.spoof" { print }' "$REGISTRY" > "$TMP" || : > "$TMP"
        printf '%s|%s|%s|%s\n' \
            "io.xsent.spoof" "$MOD_APK" "io.xsent.spoof.xposed.XSentStandaloneEntry" "$INJECT_SCOPE" >> "$TMP"
        chmod 0644 "$TMP" 2>/dev/null || true
        mv -f "$TMP" "$REGISTRY" 2>/dev/null || rm -f "$TMP"
        case "$REGISTRY" in
            /data/adb/xsent/*) chcon u:object_r:xsent_data_file:s0 "$REGISTRY" 2>/dev/null || true ;;
        esac
    done
    chown shell:shell /data/local/tmp/xsent/manager/files/xsent_modules.list 2>/dev/null || true
    chmod 0600 /data/local/tmp/xsent/manager/files/xsent_modules.list 2>/dev/null || true
    chmod 0644 /data/adb/xsent/modules.list /data/adb/xsent/modules.registry /data/local/tmp/xsent_modules.list 2>/dev/null || true

    for CFG in /data/local/tmp/xsent/manager/files/xsent_config.json /data/adb/xsent/config.json /data/local/tmp/xsent_config.json; do
        [ -f "$CFG" ] || continue
        CFG_TMP="${CFG}.xsent-spoof.$$"
        awk -v apk="$APK_PATH" '
            /"id":[[:space:]]*"io\.xsent\.spoof"/ { in_mod=1 }
            in_mod && /"apk_path":[[:space:]]*"/ {
                sub(/"apk_path":[[:space:]]*"[^"]*"/, "\"apk_path\": \"" apk "\"")
            }
            in_mod && /\}/ { in_mod=0 }
            { print }
        ' "$CFG" > "$CFG_TMP" 2>/dev/null && mv -f "$CFG_TMP" "$CFG" 2>/dev/null || rm -f "$CFG_TMP"
    done
}

system_sync_enabled() {
    case "$(get_flag system_sync_mode | tr '[:upper:]' '[:lower:]')" in
        on|1|true|yes) return 0 ;;
        *) return 1 ;;
    esac
}

# Always purge obsolete Sentinel RAM properties at service start.  This is
# safe to repeat and prevents a former module/profile from winning a reader
# race after boot.
clear_legacy_sentinel_identity() {
    resetprop 2>/dev/null | sed -n 's/^\[\(persist\.sys\.sentinel\.identity\.[^]]*\)\]:.*/\1/p' | while IFS= read -r KEY; do
        resetprop --delete "$KEY" 2>/dev/null || true
    done
}

i=0
while [ "$i" -lt 180 ]; do
    [ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ] && break
    sleep 1
    i=$((i + 1))
done
sleep 8

# Complete a fresh install/update that could not run while the module ZIP was
# flashed. The helper is idempotent and skips an APK already installed by this
# module version.
if [ -f "$MODDIR/scripts/install_xsent_apk.sh" ]; then
    chmod 0755 "$MODDIR/scripts/install_xsent_apk.sh" 2>/dev/null || true
    sh "$MODDIR/scripts/install_xsent_apk.sh" >> /data/local/tmp/xsent_apk_install.log 2>&1 || true
fi

# Keep XSent Spoof exempt from Doze/App Standby so Android 14-17+ does not
# freeze io.xsent.spoof or eBPF-block WireGuard VPN packets in the background.
cmd deviceidle whitelist +io.xsent.spoof >/dev/null 2>&1 || \
    dumpsys deviceidle whitelist +io.xsent.spoof >/dev/null 2>&1 || true

# Universal thermal & memory stability guard (all SoCs, auto-scales CPU & VM)
if [ -f "$MODDIR/scripts/thermal_guard.sh" ]; then
    chmod 0755 "$MODDIR/scripts/thermal_guard.sh" 2>/dev/null || true
    sh "$MODDIR/scripts/thermal_guard.sh" >/dev/null 2>&1 || true
fi

command -v resetprop >/dev/null 2>&1 || exit 0

AUTH_GUARD="$MODDIR/scripts/auth_guard.sh"
[ -r "$AUTH_GUARD" ] || exit 0
. "$AUTH_GUARD"
xsent_require_auth "$CONFIG_DIR" "$MODDIR" || exit 0

# post-fs-data can run before the device clock is restored. In that case the
# authorization lease is intentionally rejected there and no identity snapshot
# reaches resetprop. Re-load the authoritative snapshot after boot, when the
# lease has just been validated, so System mode cannot fall back to a stale
# runtime.prop value.
ACTIVE_PROP=""
if [ -s "$CONFIG_DIR/system.prop" ]; then
    ACTIVE_PROP="$CONFIG_DIR/system.prop"
elif [ -s "$MODDIR/runtime.prop" ]; then
    ACTIVE_PROP="$MODDIR/runtime.prop"
elif [ -s "$MODDIR/defaults.prop" ]; then
    ACTIVE_PROP="$MODDIR/defaults.prop"
fi

if [ -n "$ACTIVE_PROP" ]; then
    # The manager writes the XSent-cased namespace; retain the lowercase
    # alias for Sentinel-era boot helpers and third-party integrations.
    clear_previous_identity
    load_xsent_props "$ACTIVE_PROP"
    # Only apply global ro.* properties in Synchronize System mode, using
    # global_props.sh so unsafe HAL/SDK props are never overwritten globally.
    if system_sync_enabled && [ -f "$MODDIR/global/global_props.sh" ]; then
        . "$MODDIR/global/global_props.sh" && apply_global_props "$ACTIVE_PROP"
    fi

    if [ "$ACTIVE_PROP" = "$CONFIG_DIR/system.prop" ]; then
        cp -f "$ACTIVE_PROP" "$MODDIR/runtime.prop" 2>/dev/null || true
        cp -f "$ACTIVE_PROP" "$MODDIR/defaults.prop" 2>/dev/null || true
    fi
    cp -f "$ACTIVE_PROP" /data/local/tmp/xsent_runtime.prop 2>/dev/null || true
    cp -f "$ACTIVE_PROP" /data/local/tmp/XSent_runtime.prop 2>/dev/null || true
    cp -f "$ACTIVE_PROP" /data/system/xsent_runtime.prop 2>/dev/null && chown root:radio /data/system/xsent_runtime.prop 2>/dev/null && chmod 0640 /data/system/xsent_runtime.prop 2>/dev/null && chcon u:object_r:system_data_file:s0 /data/system/xsent_runtime.prop 2>/dev/null || true
    [ -f "$CONFIG_DIR/target.txt" ] && cp -f "$CONFIG_DIR/target.txt" /data/local/tmp/xsent_targets.list 2>/dev/null || true
    ensure_framework_registry
    # Backend/API routing is isolated from the identity engines.  XSent
    # Framework owns the process when xsentd is alive; otherwise the APK's
    # legacy Xposed or modern libxposed entry owns it.
    if [ -r "$MODDIR/runtime/dispatch.sh" ]; then
        . "$MODDIR/runtime/dispatch.sh" && xsent_dispatch_backend || true
    fi
    chown root:radio /data/local/tmp/xsent_runtime.prop /data/local/tmp/XSent_runtime.prop 2>/dev/null || true
    chmod 0640 /data/local/tmp/xsent_runtime.prop /data/local/tmp/XSent_runtime.prop 2>/dev/null || true
    chown root:radio /data/local/tmp/xsent_targets.list 2>/dev/null || true
    chmod 0640 /data/local/tmp/xsent_targets.list 2>/dev/null || true
    chcon u:object_r:system_file:s0 /data/local/tmp/xsent_runtime.prop /data/local/tmp/XSent_runtime.prop /data/local/tmp/xsent_targets.list 2>/dev/null || true
fi

[ "$(get_flag safe_test_mode)" = "on" ] && exit 0

if system_sync_enabled; then
    resetprop persist.sys.xsent.runtime.mode system 2>/dev/null || true
    resetprop persist.sys.xsent.telephony_system_server on 2>/dev/null || true
    # 1. Hardware Re-Lock (Lock Bootloader & Radio/Baseband against RIL override)
    [ -f "$MODDIR/identity/hardware.sh" ] && . "$MODDIR/identity/hardware.sh" && apply_hardware

    # 2. Core Identity Re-Apply after system_server is ready.
    [ -f "$MODDIR/identity/device.sh" ] && . "$MODDIR/identity/device.sh" && apply_identity

    # 3. SIM & Carrier Operator Telephony Lock
    [ -f "$MODDIR/telephony/sim_spoof.sh" ] && . "$MODDIR/telephony/sim_spoof.sh" && apply_sim_spoof
    # RIL/CarrierConfig may republish the physical IMEI shortly after
    # sys.boot_completed. Re-apply the legacy compatibility mirror a few
    # times, then stop; never keep a permanent writer against the modem.
    (
        sleep 5
        apply_sim_spoof
        sleep 10
        apply_sim_spoof
        sleep 20
        apply_sim_spoof
    ) >/dev/null 2>&1 &

    # 4. Network & Device IDs
    [ -f "$MODDIR/telephony/network_ids.sh" ] && . "$MODDIR/telephony/network_ids.sh" && apply_network_ids
    [ -f "$MODDIR/identifiers/device_ids.sh" ] && . "$MODDIR/identifiers/device_ids.sh" && apply_device_identifiers
else
    # Even in Fast Sync mode, when native XSent Framework (xsentd) is NOT active,
    # apply boot-safe/HAL-safe device identity & ROM-leak cleanup after boot so
    # native __system_property_get (Shopee, TikTok, Google Login) never sees the
    # physical device after reboot.
    if [ "$(get_flag runtime.backend | tr '[:upper:]' '[:lower:]')" != "xsent" ]; then
        [ -f "$MODDIR/identity/device.sh" ] && . "$MODDIR/identity/device.sh" && apply_identity
    fi
fi

# 5. Shield & Anti-Detection Late Lock
[ -f "$MODDIR/shield/hide_root.sh" ] && sh "$MODDIR/shield/hide_root.sh" || true

# 6. Native Mock Location & Timezone (run in subshell so exit 0 never aborts service.sh)
system_sync_enabled && [ -f "$MODDIR/location/apply_location.sh" ] && sh "$MODDIR/location/apply_location.sh" || true

# 7. Auto-restore Floating Quick Panel after reboot (including System Sync reboots)
FLOATING_PREFS=""
for p in /data/user/0/io.xsent.spoof/shared_prefs/XSent_floating_prefs.xml /data/data/io.xsent.spoof/shared_prefs/XSent_floating_prefs.xml; do
    if [ -f "$p" ]; then
        FLOATING_PREFS="$p"
        break
    fi
done
if [ -n "$FLOATING_PREFS" ] && grep -q 'name="floating_controller" value="true"' "$FLOATING_PREFS" 2>/dev/null; then
    (
        sleep 6
        appops set io.xsent.spoof SYSTEM_ALERT_WINDOW allow >/dev/null 2>&1 || true
        am start-foreground-service -n io.xsent.spoof/.service.FloatingControlService >/dev/null 2>&1 || \
            am startservice -n io.xsent.spoof/.service.FloatingControlService >/dev/null 2>&1 || true
    ) &
fi

sync
exit 0
