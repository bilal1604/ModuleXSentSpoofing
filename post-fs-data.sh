#!/system/bin/sh
# XSent Spoof v1.0 - Master Early Boot Orchestrator (post-fs-data)

export PATH="/data/adb/ksu/bin:/data/adb/ap/bin:/data/adb/magisk:/data/adb/mksu/bin:/data/adb/sukisu/bin:/data/adb/ksud:/data/adb/bin:/sbin:/debug_ramdisk:/system/bin:/system/xbin:/vendor/bin:$PATH"

MODDIR=${0%/*}
CONFIG_DIR="/data/adb/xsent-spoof"
CONFIG_PROP="$CONFIG_DIR/system.prop"
RUNTIME_PROP="$MODDIR/runtime.prop"
DEFAULT_PROP="$MODDIR/defaults.prop"

command -v resetprop >/dev/null 2>&1 || exit 0

AUTH_GUARD="$MODDIR/scripts/auth_guard.sh"
[ -r "$AUTH_GUARD" ] || exit 0
. "$AUTH_GUARD"
xsent_require_auth "$CONFIG_DIR" "$MODDIR" || exit 0

validate_identity_snapshot() {
    PROP_FILE="$1"
    [ -s "$PROP_FILE" ] || return 1
    for KEY in brand manufacturer marketing marketing_name device_name tech_model model device product board platform soc_model soc_manufacturer fingerprint os release sdk security_patch; do
        # A literal dot followed by any value is portable across toybox/busybox.
        # Some Android toybox grep builds do not implement the GNU BRE \+ token.
        grep -qi "^persist\.sys\.[xX][sS][eE][nN][tT]\.identity\.$KEY=." "$PROP_FILE" 2>/dev/null || return 1
    done
    OS_VALUE="$(sed -n -e 's/^[pP][eE][rR][sS][iI][sS][tT]\.[sS][yY][sS]\.[xX][sS][eE][nN][tT]\.identity\.os=//p' "$PROP_FILE" | tail -n 1)"
    RELEASE_VALUE="$(sed -n -e 's/^[pP][eE][rR][sS][iI][sS][tT]\.[sS][yY][sS]\.[xX][sS][eE][nN][tT]\.identity\.release=//p' "$PROP_FILE" | tail -n 1)"
    [ "$OS_VALUE" = "$RELEASE_VALUE" ]
}

clear_stale_identity() {
    PROP_FILE="$1"
    # Drop the previous boot's identity before resetprop -f republishes it.
    # A key present in both profiles must not keep its old RAM value.
    resetprop 2>/dev/null | sed -n 's/^\[\(persist\.sys\.[xX][sS][eE][nN][tT]\.[^]]*\)\]:.*/\1/p' | while IFS= read -r KEY; do
        case "$KEY" in
            persist.sys.[xX][sS][eE][nN][tT].identity.physical_*) continue ;;
            persist.sys.[xX][sS][eE][nN][tT].auth.*) continue ;;
        esac
        resetprop --delete "$KEY" 2>/dev/null || true
    done
    : "$PROP_FILE"
}

get_id() {
    resetprop "persist.sys.xsent.identity.$1" 2>/dev/null
}
get_flag() {
    resetprop "persist.sys.xsent.$1" 2>/dev/null
}

system_sync_enabled() {
    case "$(get_flag system_sync_mode | tr '[:upper:]' '[:lower:]')" in
        on|1|true|yes) return 0 ;;
        *) return 1 ;;
    esac
}

# Profiles created by the older Sentinel module can survive in resetprop RAM
# after a module upgrade.  They must never coexist with the XSent snapshot.
clear_legacy_sentinel_identity() {
    resetprop 2>/dev/null | sed -n 's/^\[\(persist\.sys\.sentinel\.[^]]*\)\]:.*/\1/p' | while IFS= read -r KEY; do
        resetprop --delete "$KEY" 2>/dev/null || true
    done
}

purge_legacy_sdk_flag() {
    for PROP_FILE in "$CONFIG_PROP" "$RUNTIME_PROP" /data/local/tmp/XSent_runtime.prop; do
        [ -f "$PROP_FILE" ] || continue
        sed -i '/^persist\.sys\.xsent\.experimental_sdk_spoof=/d' "$PROP_FILE" 2>/dev/null || true
    done
    resetprop --delete persist.sys.xsent.experimental_sdk_spoof 2>/dev/null || true
}

# Older builds wrote verified-boot / lock-state props into system.prop, which
# `resetprop -f` then applied GLOBALLY. That global spoof crashes Tencent SOTER
# on KernelSU/APatch because the service reads the spoofed value while its TEE
# attestation certificate still carries the physical unlocked state. Strip
# those lines from upgraded installations unless the user explicitly opted in.
purge_legacy_boot_state() {
    # Read the opt-in flag from the snapshot files directly: at this point in
    # early boot the live resetprop value may not be loaded yet.
    for PROP_FILE in "$CONFIG_PROP" "$RUNTIME_PROP" "$DEFAULT_PROP"; do
        [ -f "$PROP_FILE" ] || continue
        if [ "$(sed -n 's/^persist\.sys\.xsent\.spoof_verified_boot=//p' "$PROP_FILE" | tail -n 1 | tr '[:upper:]' '[:lower:]')" = "on" ]; then
            return 0
        fi
    done
    for PROP_FILE in "$CONFIG_PROP" "$RUNTIME_PROP" "$DEFAULT_PROP" /data/local/tmp/XSent_runtime.prop; do
        [ -f "$PROP_FILE" ] || continue
        sed -i \
            -e '/^ro\.boot\.vbmeta\.device_state=/d' \
            -e '/^vendor\.boot\.vbmeta\.device_state=/d' \
            -e '/^ro\.boot\.verifiedbootstate=/d' \
            -e '/^vendor\.boot\.verifiedbootstate=/d' \
            -e '/^ro\.boot\.flash\.locked=/d' \
            -e '/^ro\.boot\.veritymode=/d' \
            -e '/^sys\.oem_unlock_allowed=/d' \
            -e '/^ro\.secureboot\.lockstate=/d' \
            -e '/^ro\.boot\.secureboot=/d' \
            -e '/^ro\.boot\.realmebootstate=/d' \
            -e '/^ro\.boot\.realme\.lockstate=/d' \
            -e '/^ro\.boot\.oppobootstate=/d' \
            -e '/^ro\.boot\.oppo\.lockstate=/d' \
            -e '/^ro\.is_ever_orange=/d' \
            -e '/^ro\.boot\.orange_state=/d' \
            -e '/^ro\.boot\.vivobootstate=/d' \
            -e '/^ro\.boot\.vivo\.lockstate=/d' \
            "$PROP_FILE" 2>/dev/null || true
    done
    # Do not touch the live bootloader properties. At post-fs-data they still
    # contain the physical values; resetprop deletion would make the keys empty
    # and can be just as inconsistent for TEE/SOTER as spoofed values.
}

load_xsent_props() {
    PROP_FILE="$1"
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in
            persist.sys.[xX][sS][eE][nN][tT].*=*) ;;
            *) continue ;;
        esac
        KEY="${line%%=*}"
        VALUE="${line#*=}"
        resetprop -n "$KEY" "$VALUE" 2>/dev/null || resetprop "$KEY" "$VALUE" 2>/dev/null || true
    done < "$PROP_FILE"
}

purge_legacy_sim_props() {
    # Strip hardcoded global RIL / SIM / Radio properties from snapshot prop
    # files so RILD, CarrierConfig, IMS, and WifiCountryCode always read real
    # modem state (prevents "No SIM" / unreadable SIM and 5GHz Wi-Fi lockouts).
    for PROP_FILE in "$CONFIG_PROP" "$RUNTIME_PROP" "$DEFAULT_PROP" /data/local/tmp/XSent_runtime.prop; do
        [ -f "$PROP_FILE" ] || continue
        sed -i \
            -e '/^gsm\.sim\./d' \
            -e '/^gsm\.operator\./d' \
            -e '/^gsm\.baseband\./d' \
            -e '/^gsm\.version\.baseband/d' \
            -e '/^persist\.radio\.imei/d' \
            -e '/^persist\.vendor\.radio\.imei/d' \
            -e '/^persist\.radio\.version=/d' \
            -e '/^ril\.imei/d' \
            -e '/^ril\.meid/d' \
            -e '/^ril\.imeisv/d' \
            -e '/^ril\.baseband\.version=/d' \
            -e '/^ro\.ril\.oem\.imei/d' \
            "$PROP_FILE" 2>/dev/null || true
    done
}

purge_legacy_sdk_flag
purge_legacy_boot_state
purge_legacy_sim_props
[ "$(get_flag safe_test_mode)" = "on" ] && exit 0

# Seed the selected synchronization layer from the active snapshot.
ACTIVE_PROP=""
if [ -f "$CONFIG_PROP" ]; then
    ACTIVE_PROP="$CONFIG_PROP"
elif [ -f "$RUNTIME_PROP" ]; then
    ACTIVE_PROP="$RUNTIME_PROP"
elif [ -f "$DEFAULT_PROP" ]; then
    ACTIVE_PROP="$DEFAULT_PROP"
fi

[ -n "$ACTIVE_PROP" ] || exit 0
validate_identity_snapshot "$ACTIVE_PROP" || exit 0

# Do not let a profile left by the old Sentinel branding win in a framework
# reader after XSent becomes the authoritative module.
resetprop 2>/dev/null | sed -n 's/^\[\(persist\.sys\.sentinel\.identity\.[^]]*\)\]:.*/\1/p' | while IFS= read -r KEY; do
    resetprop --delete "$KEY" 2>/dev/null || true
done
clear_stale_identity "$ACTIVE_PROP"

# Keep the rebranded XSent namespace interoperable with the Sentinel-era
# lowercase helpers loaded below. This must happen before mode/core checks.
load_xsent_props "$ACTIVE_PROP"
clear_legacy_sentinel_identity

    # persist.sys.xsent.* properties are safely published via load_xsent_props above.
    # We do NOT run resetprop -f on ACTIVE_PROP to avoid overwriting host OS version/SDK.

# Keep runtime mirrors and caller target lists readable by root/radio. Hide
# lists remain root-only because they are concealment policy.
cp -f "$ACTIVE_PROP" /data/local/tmp/xsent_runtime.prop 2>/dev/null || true
cp -f "$ACTIVE_PROP" /data/local/tmp/XSent_runtime.prop 2>/dev/null || true
[ -f "$CONFIG_DIR/target.txt" ] && cp -f "$CONFIG_DIR/target.txt" /data/local/tmp/xsent_targets.list 2>/dev/null || true
[ -f "$CONFIG_DIR/shield_blacklist.txt" ] && cp -f "$CONFIG_DIR/shield_blacklist.txt" /data/local/tmp/xsent_hide.list 2>/dev/null || true
chown root:radio /data/local/tmp/xsent_runtime.prop /data/local/tmp/XSent_runtime.prop 2>/dev/null || true
chmod 0640 /data/local/tmp/xsent_runtime.prop /data/local/tmp/XSent_runtime.prop 2>/dev/null || true
chown root:radio /data/local/tmp/xsent_targets.list 2>/dev/null || true
chmod 0640 /data/local/tmp/xsent_targets.list 2>/dev/null || true
chown root:root /data/local/tmp/xsent_hide.list 2>/dev/null || true
chmod 0600 /data/local/tmp/xsent_hide.list 2>/dev/null || true
chcon u:object_r:system_file:s0 /data/local/tmp/xsent_runtime.prop /data/local/tmp/XSent_runtime.prop /data/local/tmp/xsent_targets.list /data/local/tmp/xsent_hide.list 2>/dev/null || true

# Never leave a root-level system.prop in the Magisk/KSU module directory.
rm -f "$MODDIR/system.prop" 2>/dev/null || true

# Global ro.* / vendor.* / settings / ROM-leak mutations in Synchronize System
# mode are deferred to service.sh (after sys.boot_completed=1). Running them
# synchronously in post-fs-data before HALs, keystore2, and system_server start
# causes bootloops on KernelSU/APatch and spawns `settings` before Android is up.

# 5. Verified Boot & Lock State Cloak
# Global boot-state spoofing is DISABLED by default. Applying
# ro.boot.verifiedbootstate / ro.boot.flash.locked / ro.boot.vbmeta.device_state
# globally makes Tencent SOTER (com.tencent.soter.soterserver) read spoofed
# values while its TEE attestation certificate still carries the physical
# unlocked state, which crashes the service on KernelSU/APatch. Target apps
# still receive these values per-process via the XSent hook
# (XSentModule.hookBootStateProps). Opt back in only if a specific app
# requires a global value and you accept the SOTER risk.
if [ "$(resetprop persist.sys.xsent.spoof_verified_boot 2>/dev/null)" = "on" ]; then
    [ -f "$MODDIR/global/verified_boot.sh" ] && . "$MODDIR/global/verified_boot.sh" && apply_verified_boot
fi

# 6. Shield & Anti-Detection (run in subshell so exit 0 inside never aborts post-fs-data)
[ -f "$MODDIR/shield/hide_root.sh" ] && MODDIR="$MODDIR" sh "$MODDIR/shield/hide_root.sh" || true

# 7. Framework Scope Synchronization
[ -f "$MODDIR/framework/scope_sync.sh" ] && . "$MODDIR/framework/scope_sync.sh" && sync_lsposed_scope

# Do not detect or publish a backend here. XSent Framework, Xposed providers,
# and even the final property area are not ready during post-fs-data. The
# runtime dispatcher executes from service.sh after boot completion.

if [ -f "$CONFIG_DIR/target.txt" ]; then
    TARGET_COUNT="$(grep -Ev '^[[:space:]]*($|#)' "$CONFIG_DIR/target.txt" 2>/dev/null | wc -l)"
    [ "$TARGET_COUNT" -gt 0 ] && resetprop persist.sys.xsent.active_targets "$TARGET_COUNT" 2>/dev/null
fi

sync
exit 0
