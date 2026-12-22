#!/system/bin/sh
# XSent Spoof Clearing - App Data & Cache Cleaner
# Usage: sh clear_app.sh <package_name> [safe|medium|hard|fresh]
#
# Modes:
#   safe   - pm clear only
#   medium - pm clear + cache/webview/user_de + SSAID
#   hard   - medium + full data wipe (preserves lib symlink)
#   fresh  - hard + universal fresh-login scrub for TikTok/Shopee/Tokopedia/
#            Gojek/Grab (and any other target): sdcard brand remnants,
#            WebView/cookies, MMKV/DataStore leftovers, Firebase/IID/FCM,
#            DRM, keystore and AccountManager remnants, plus GMS checkin
#            signals that would otherwise link a new profile to the old device.

export PATH="/data/adb/ksu/bin:/data/adb/ap/bin:/data/adb/magisk:/data/adb/mksu/bin:/data/adb/sukisu/bin:/data/adb/ksud:/data/adb/bin:/sbin:/debug_ramdisk:/system_ext/bin:/system_ext/xbin:/product/bin:/product/xbin:/system/bin:/system/xbin:/vendor/bin:$PATH"

PKG="$1"
MODE="$2"
[ -z "$MODE" ] && MODE="medium"

[ -z "$PKG" ] && exit 1
[ "$PKG" = "io.xsent.spoof" ] && exit 0
# SOTER is a Tencent system service; clearing/stopping it makes it crash on
# some devices (notably KernelSU). Never touch it.
[ "$PKG" = "com.tencent.soter.soterserver" ] && exit 0

# 1. Force Stop Process
am force-stop "$PKG" 2>/dev/null || true
# Match only the Android package process (and its colon-suffixed services).
# A broad -f match also matches this script's own command line because PKG is
# passed as an argument, terminating the cleaner before `pm clear` runs.
pkill -9 -f "^$PKG(:|$)" 2>/dev/null || true

# 2. Safe Clear: Standard pm clear
pm clear "$PKG" 2>/dev/null || true

# 3. Medium & Hard: Deep storage & cache purge
if [ "$MODE" = "medium" ] || [ "$MODE" = "hard" ] || [ "$MODE" = "fresh" ]; then
    rm -rf "/data/data/$PKG/cache" "/data/data/$PKG/code_cache" "/data/data/$PKG/app_webview" 2>/dev/null || true
    rm -rf "/data/user/0/$PKG/cache" "/data/user/0/$PKG/code_cache" 2>/dev/null || true
    find "/data/user_de/0/$PKG" -mindepth 1 -delete 2>/dev/null || true
    mkdir -p "/data/user_de/0/$PKG" 2>/dev/null || true
    rm -rf "/sdcard/Android/data/$PKG/cache" "/sdcard/Android/media/$PKG" "/data/media/0/Android/data/$PKG/cache" 2>/dev/null || true

    # Delete SSAID (Android ID for this specific app)
    settings delete ssaid "$PKG" 2>/dev/null || true
fi

# 4. Hard/Fresh Clear: Complete data wipe (preserves 'lib' symlink to prevent crash on reopen)
if [ "$MODE" = "hard" ] || [ "$MODE" = "fresh" ]; then
    find "/data/data/$PKG" "/data/user/0/$PKG" -mindepth 1 -not -name lib -delete 2>/dev/null || true
    find "/data/user_de/0/$PKG" -mindepth 1 -delete 2>/dev/null || true
    mkdir -p "/data/user_de/0/$PKG" 2>/dev/null || true
    rm -rf "/data/media/0/Android/data/$PKG" "/data/media/0/Android/media/$PKG" "/sdcard/Android/data/$PKG" "/sdcard/Android/obb/$PKG" 2>/dev/null || true

    # Repair native lib symlink if needed
    realLib=$(ls -d /data/app/~~*/*"$PKG"*/lib/* 2>/dev/null | head -n 1)
    [ -z "$realLib" ] && realLib=$(ls -d /data/app/*"$PKG"*/lib/* 2>/dev/null | head -n 1)
    if [ -n "$realLib" ]; then
        ln -sf "$realLib" "/data/data/$PKG/lib" 2>/dev/null || true
        ln -sf "$realLib" "/data/user/0/$PKG/lib" 2>/dev/null || true
    fi

    uid=$(dumpsys package "$PKG" 2>/dev/null | grep -m1 'userId=' | sed 's/.*userId=//;s/[^0-9].*//')
    if [ -n "$uid" ]; then
        chown "$uid:$uid" "/data/user_de/0/$PKG" 2>/dev/null || true
        chmod 700 "/data/user_de/0/$PKG" 2>/dev/null || true
    fi
fi

# 5. Fresh scrub: remnants that survive pm clear / hard wipe and would link a
# new profile to the previous device/account. Generic on purpose so it covers
# TikTok, Shopee, Tokopedia, Gojek, Grab and any other target without a
# per-APK allowlist. Never touches DCIM/Pictures/Downloads/Documents.
if [ "$MODE" = "fresh" ]; then
    # a) Brand sdcard remnants outside Android/data (caches, logs, SDK dirs
    # keyed by brand, not by package, so hard wipe misses them).
    for d in \
        "/sdcard/.tiktok" "/sdcard/TikTok" "/sdcard/.aweme" "/sdcard/snssdk" "/sdcard/.snssdk" \
        "/sdcard/Shopee" "/sdcard/.shopee" \
        "/sdcard/Tokopedia" "/sdcard/.tokopedia" \
        "/sdcard/Gojek" "/sdcard/.gojek" \
        "/sdcard/Grab" "/sdcard/.grab" \
        "/data/media/0/.tiktok" "/data/media/0/TikTok" "/data/media/0/.aweme" "/data/media/0/snssdk" "/data/media/0/.snssdk" \
        "/data/media/0/Shopee" "/data/media/0/.shopee" \
        "/data/media/0/Tokopedia" "/data/media/0/.tokopedia" \
        "/data/media/0/Gojek" "/data/media/0/.gojek" \
        "/data/media/0/Grab" "/data/media/0/.grab"; do
        rm -rf "$d" 2>/dev/null || true
    done

    # b) GMS-side device-register signals (checkin / clearcut / measurement /
    # snet caches). Account databases are preserved so the Google login
    # itself survives; only telemetry caches are dropped.
    for gbase in "/data/data/com.google.android.gms" "/data/user/0/com.google.android.gms"; do
        rm -rf "$gbase/files/clearcut" "$gbase/files/checkin" 2>/dev/null || true
        rm -rf "$gbase/files/measurement" "$gbase/files/snet" "$gbase/files/droidguard" 2>/dev/null || true
        rm -rf "$gbase/cache" "$gbase/code_cache" 2>/dev/null || true
        # Per-app Firebase/IID/FCM references inside GMS prefs: only remove
        # complete single-line XML entries matching the exact escaped package
        # name so multi-line XML tags are never corrupted.
        ESC_PKG="$(printf '%s' "$PKG" | sed 's/\./\\./g')"
        for f in "$gbase"/shared_prefs/*.xml; do
            [ -f "$f" ] || continue
            if grep -qF "$PKG" "$f" 2>/dev/null; then
                sed -i "/^[[:space:]]*<[^>]*${ESC_PKG}[^>]*>.*<\/[^>]*>[[:space:]]*$/d; /^[[:space:]]*<[^>]*${ESC_PKG}[^>]*\/>[[:space:]]*$/d" "$f" 2>/dev/null || true
            fi
        done
    done
    for sbase in "/data/data/com.google.android.gsf" "/data/user/0/com.google.android.gsf"; do
        rm -rf "$sbase/cache" "$sbase/code_cache" "$sbase/files/checkin" 2>/dev/null || true
    done

    # c) AccountManager remnants for this package. accounts.db lives outside
    # app data so pm clear never touches it; in-app logins (TikTok/Shopee/
    # Tokopedia/Gojek/Grab tokens) are already gone via the hard wipe above.
    for adb in /data/system/users/*/accounts.db /data/system/accounts.db; do
        [ -f "$adb" ] || continue
        sqlite3 "$adb" "DELETE FROM accounts WHERE type LIKE '%$PKG%' OR name LIKE '%$PKG%';" 2>/dev/null || true
        sqlite3 "$adb" "DELETE FROM extras WHERE accounts_id NOT IN (SELECT _id FROM accounts);" 2>/dev/null || true
        sqlite3 "$adb" "DELETE FROM authtokens WHERE accounts_id NOT IN (SELECT _id FROM accounts);" 2>/dev/null || true
    done

    # d) Keystore blobs owned by this app's UID (auth keys, FCM keys).
    uid=$(dumpsys package "$PKG" 2>/dev/null | grep -m1 'userId=' | sed 's/.*userId=//;s/[^0-9].*//')
    if [ -n "$uid" ]; then
        rm -f /data/misc/keystore/user_0/"$uid"_* 2>/dev/null || true
    fi

    # e) Re-stop after scrub so nothing holds stale handles, and drop the
    # SSAID entry again (medium already did; harmless to repeat).
    am force-stop "$PKG" 2>/dev/null || true
    pkill -9 -f "^$PKG(:|$)" 2>/dev/null || true
    am force-stop com.google.android.gms 2>/dev/null || true
    settings delete ssaid "$PKG" 2>/dev/null || true
fi

sync
exit 0
