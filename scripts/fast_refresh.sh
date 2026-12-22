#!/system/bin/sh
# XSent Spoof Runtime Endpoint - Safe Fast Refresh (Anti-Blank Screen)
# Called by XSent APK on Fast Reboot

export PATH="/data/adb/ksu/bin:/data/adb/ap/bin:/data/adb/magisk:/data/adb/mksu/bin:/data/adb/sukisu/bin:/data/adb/ksud:/data/adb/bin:/sbin:/debug_ramdisk:/system_ext/bin:/system_ext/xbin:/product/bin:/product/xbin:/system/bin:/system/xbin:/vendor/bin:$PATH"

MODDIR="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG_DIR="/data/adb/xsent-spoof"

# Only fall back when dispatch could not start the publisher. A publisher
# failure must reach the caller without running the entire operation twice.
if [ ! -f "$MODDIR/runtime/dispatch.sh" ]; then
    exit 1
fi
. "$MODDIR/runtime/dispatch.sh"
xsent_dispatch_mode fast
PUBLISH_STATUS=$?

if [ "$PUBLISH_STATUS" -ne 0 ] && [ ! -r "$_entry" ] && [ -r "$MODDIR/scripts/apply_runtime.sh" ]; then
    XSENT_RUNTIME_MODE=fast sh "$MODDIR/scripts/apply_runtime.sh"
    PUBLISH_STATUS=$?
fi

# Perf/dedup: skip the target teardown when the caller already performs the
# authoritative post-restore refresh itself (XSent APK sets XSENT_SKIP_REFRESH=1
# during a full Fast Sync, where ApplySpoofUseCase force-stops the same targets
# AFTER app-data restore). Without the env (standalone/fallback callers), the
# teardown runs exactly as before, so no behavior changes for those paths.
if [ "$XSENT_SKIP_REFRESH" != "1" ]; then

# 2. Stop every live XSent/XSent scope target exactly once. Scope comes from
# the framework registry and profile target files; package names are never built in.
XSENT_SCOPES=""
for registry in /data/local/tmp/xsent_modules.list /data/adb/xsent/modules.list /data/adb/xsent/modules.registry; do
    [ -r "$registry" ] || continue
    _reg_scope="$(awk -F'|' '$1 == "io.xsent.spoof" { print $4 }' "$registry" 2>/dev/null | tr ',' '\n')"
    [ -n "$_reg_scope" ] && XSENT_SCOPES="$XSENT_SCOPES
$_reg_scope"
done
FILE_PACKAGES="$(cat "$CONFIG_DIR/target.txt" "$CONFIG_DIR/user_targets.txt" 2>/dev/null)"
SYSTEM_TARGETS="com.android.settings com.android.dialer com.google.android.dialer com.android.vending com.google.android.gms com.google.android.gsf"
SEEN=" "
CURRENT_USER="$(am get-current-user 2>/dev/null | tr -cd '0-9')"
[ -n "$CURRENT_USER" ] || CURRENT_USER=0
for scoped_process in $XSENT_SCOPES $FILE_PACKAGES $SYSTEM_TARGETS; do
    pkg="${scoped_process%%:*}"
    case "$pkg" in
        io.xsent.spoof|all|''|*[!A-Za-z0-9_.]*) continue ;;
    esac
    case "$pkg" in
        *.*) ;;
        *) continue ;;
    esac
    # Never force-stop/SIGKILL critical telephony, system UI, or SOTER services.
    case "$pkg" in
        android|com.android.phone|com.android.systemui|com.android.server.telecom|com.android.providers.telephony|com.tencent.soter.soterserver) continue ;;
    esac
    case "$SEEN" in
        *" $pkg "*) continue ;;
    esac
    SEEN="$SEEN$pkg "
    cmd activity force-stop --user "$CURRENT_USER" "$pkg" 2>/dev/null || cmd activity force-stop "$pkg" 2>/dev/null || am force-stop --user "$CURRENT_USER" "$pkg" 2>/dev/null || am force-stop "$pkg" 2>/dev/null || true
    pkill -9 -f "^$pkg(:|$)" 2>/dev/null || true
done

# 3. Clean GMS clearcut cache once.
[ -f "$MODDIR/clearing/gms_clearcut.sh" ] && XSENT_TARGETS_STOPPED=1 sh "$MODDIR/clearing/gms_clearcut.sh"

fi  # XSENT_SKIP_REFRESH guard

exit "$PUBLISH_STATUS"
