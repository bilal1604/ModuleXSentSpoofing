#!/system/bin/sh
# Manual Fast and System sync. Keep temporary snapshots in the private config dir.
export PATH="/data/adb/ksu/bin:/data/adb/ap/bin:/data/adb/magisk:/data/adb/mksu/bin:/data/adb/sukisu/bin:/data/adb/ksud:/data/adb/bin:/sbin:/debug_ramdisk:/system_ext/bin:/system_ext/xbin:/product/bin:/product/xbin:/system/bin:/system/xbin:/vendor/bin:$PATH"
MODDIR="$(cd "$(dirname "$0")/.." && pwd)" || exit 1
CONFIG_DIR="/data/adb/xsent-spoof"
CONFIG_PROP="$CONFIG_DIR/system.prop"
command -v resetprop >/dev/null 2>&1 || exit 127
[ -s "$CONFIG_PROP" ] || exit 1
timing() {
    [ "${XSENT_TIMING:-0}" = 1 ] || return 0
    _now="$(date +%s%3N 2>/dev/null)"
    case "$_now" in *[!0-9]*|'') return 0 ;; esac
    if [ -n "${_last_ms:-}" ]; then
        printf 'XSentTiming mode=%s stage=%s ms=%s\n' "$XSENT_RUNTIME_MODE" "$1" "$((_now - _last_ms))"
    fi
    _last_ms="$_now"
}

timing start
WORK="$(mktemp -d "$CONFIG_DIR/.apply.XXXXXX")" || exit 1
trap 'rm -rf "$WORK"' EXIT
trap 'exit 1' HUP INT TERM

# On Android mksh, printf launches /system/bin/printf for every row.
case "${KSH_VERSION:-}" in
    *MIRBSD*) write_line() { print -r -- "$1"; } ;;
    *) write_line() { printf '%s\n' "$1"; } ;;
esac

# Android mksh can take seconds to trim a wildcard prefix from a large dump.
# Split only on newlines, with pathname expansion off. Match one row at a time.
_nl='
'
lookup_value() {
    # Called from command substitutions. Avoid creating a second process for
    # every field, and restore word splitting and globbing for direct callers.
    _saved_ifs="$IFS"
    _saved_opts="$-"
    set -f
    IFS="$_nl"
    for _row in $2; do
        case "$_row" in
            "$1="*) write_line "${_row#*=}"; break ;;
        esac
    done
    IFS="$_saved_ifs"
    case "$_saved_opts" in *f*) ;; *) set +f ;; esac
}

# Keep only the six values read by helpers. Their two enumerations need names
# only, so stream those from a separate file without scanning it for lookups.
read_before() {
    "$1" 2>/dev/null | awk -v names="$WORK/names" '
    /^\[[^]]+\]: \[.*\]$/ {
        pos=index($0,"]: [")
        k=substr($0,2,pos-2)
        print "[" k "]: []" > names
        seen=1
        if (k ~ /^(sys\.boot_completed|persist\.sys\.xsent\.system_sync_mode|ro\.boot\.product\.hardware\.sku|persist\.vendor\.camera\.model|vendor\.usb\.product_string|vendor\.camera\.aux\.packagelist)$/)
            print k "=" substr($0,pos+4,length($0)-pos-4)
    }
    END { if (!seen) exit 1 }'
}
_before="$(read_before getprop)" || _before="$(read_before resetprop)" || exit 3
before_value() { lookup_value "$1" "$_before"; }
_boot_completed="$(before_value sys.boot_completed)"
case "${XSENT_RUNTIME_MODE:-}" in
    fast|system) ;;
    "") case "$(before_value persist.sys.xsent.system_sync_mode | tr '[:upper:]' '[:lower:]')" in
            on|1|true|yes) XSENT_RUNTIME_MODE=system ;;
            *) XSENT_RUNTIME_MODE=fast ;;
        esac ;;
    *) exit 2 ;;
esac

timing preflight

# Validate before changing any file. Preserve order on already-normalized snapshots
# so the APK and script produce byte-identical files. Never source property values.
prepare_snapshot() {
    lease="$CONFIG_DIR/auth.lease"
    [ -f "$lease" ] || lease=/dev/null
    LC_ALL=C awk -v dir="$WORK" -v mode="$XSENT_RUNTIME_MODE" -v lease="$lease" '
    BEGIN {
        prefix = "persist.sys.xsent.identity."
        n = split("brand manufacturer marketing marketing_name device_name tech_model model device product board platform soc_model soc_manufacturer fingerprint os release sdk security_patch", required, " ")
        for (i=1; i<=n; i++) known[required[i]]=1
        split("ro.boot.vbmeta.device_state vendor.boot.vbmeta.device_state ro.boot.verifiedbootstate vendor.boot.verifiedbootstate ro.boot.flash.locked ro.boot.veritymode sys.oem_unlock_allowed ro.secureboot.lockstate ro.boot.secureboot ro.boot.realmebootstate ro.boot.realme.lockstate ro.boot.oppobootstate ro.boot.oppo.lockstate ro.is_ever_orange ro.boot.orange_state ro.boot.vivobootstate ro.boot.vivo.lockstate", boot, " ")
        for (i in boot) restricted[boot[i]]=1
        if (mode=="system") {
            while ((getline row < lease) > 0) {
                if (row !~ /^(verified_at_ms|expires_at_ms|alg|public_key|signature|payload)=/) continue
                p=index(row,"=")
                auth[substr(row,1,p-1)]=substr(row,p+1)
            }
            close(lease)
            signed=length(auth["payload"]) > 0
        }
    }
    function emit(line, k) {
        if (!allow_boot && k in restricted) return
        print line
        if (k == "" || k ~ /^#/) return
        # Writable Android properties have 91 payload bytes. XSent reads the
        # complete user agent from the snapshot first. Keep oversized values
        # there and let check_batch remove a previous, shorter RAM value.
        if (k == "persist.sys.xsent.identity.user_agent" && length(line)-length(k)-1 > 91) {
            print line > (dir "/long_ua")
            return
        }
        if (k ~ /^persist\.sys\.xsent\.auth\.(token|android_id|token_hash|payload)$/) return
        if (k ~ /^(ro\.board\.platform|ro\.hardware|ro\.product\.cpu\.abi|ro\.product\.cpu\.abilist|ro\.zygote|ro\.arch)$/ ||
            k ~ /\.(build\.version\.sdk|sdk_int)$/) return
        if (mode == "fast" && k !~ /^(persist\.sys\.[xX][sS][eE][nN][tT]\.|ro\.|gsm\.|ril\.|sys\.)/) return
        print line > (dir "/base")
    }
    {
        sub(/\r$/, "")
        lines[NR]=$0
        p=index($0,"=")
        if (!p || /^#/) next
        k=substr($0,1,p-1)
        keys[NR]=k
        v=substr($0,p+1)
        if (tolower(k) == "persist.sys.xsent.spoof_verified_boot") allow_boot=(tolower(v) == "on")
        if (index(tolower(k),prefix) == 1) {
            name=substr(tolower(k),length(prefix)+1)
            if (name in known) {
                field[NR]=name
                last[name]=NR
                id[name]=v
            }
        }
    }
    END {
        if (!length(id["manufacturer"])) id["manufacturer"]=id["brand"]
        if (!length(id["model"])) id["model"]=id["tech_model"]
        if (!length(id["tech_model"])) id["tech_model"]=id["model"]
        if (!length(id["marketing_name"])) id["marketing_name"]=id["marketing"]
        if (!length(id["marketing_name"])) id["marketing_name"]=id["tech_model"]
        id["marketing"]=id["device_name"]=id["marketing_name"]
        if (!length(id["os"])) id["os"]=id["release"]
        id["release"]=id["os"]
        for (i=1; i<=n; i++) if (!length(id[required[i]])) exit 2
        for (i=1; i<=NR; i++) {
            if (signed && keys[i] ~ /^persist\.sys\.xsent\.auth(\.|_valid$)/) continue
            if (!(i in field)) emit(lines[i],keys[i])
            else if (last[field[i]] == i) emit(prefix field[i] "=" id[field[i]],prefix field[i])
        }
        for (i=1; i<=n; i++) {
            name=required[i]
            if (!(name in last)) emit(prefix name "=" id[name],prefix name)
        }
        if (signed) {
            prefix="persist.sys.xsent.auth"
            emit(prefix "_valid=1",prefix "_valid")
            n=split("verified_at_ms expires_at_ms alg public_key signature payload",names," ")
            for (i=1; i<=n; i++) if (names[i] in auth) {
                k=prefix "." names[i]
                emit(k "=" auth[names[i]],k)
            }
            for (i=0; i<10 && i*80<length(auth["payload"]); i++) {
                k=prefix ".p" i
                emit(k "=" substr(auth["payload"],i*80+1,80),k)
            }
            print "1" > (dir "/signed")
        }
    }' "$CONFIG_PROP" > "$WORK/snapshot" || return 2
    [ -s "$WORK/base" ] && [ -s "$WORK/snapshot" ] || return 2
    if ! cmp -s "$WORK/snapshot" "$CONFIG_PROP"; then
        chmod 0600 "$WORK/snapshot" && mv -f "$WORK/snapshot" "$CONFIG_PROP" || return 1
    fi
}

# Read the requested values directly. An omitted field must not inherit the
# previous profile during preparation. Values are data, never shell source.
get_id() { lookup_value "persist.sys.xsent.identity.$1" "$_snapshot"; }
get_flag() { lookup_value "persist.sys.xsent.$1" "$_snapshot"; }

# One post-batch dump supplies the readback, stale-key set and native safety check.
# Prefix comparisons with a letter so awk cannot coerce e.g. "001" to "1".
check_batch() {
    "$1" 2>/dev/null | awk -v dir="$WORK" -v mode="$XSENT_RUNTIME_MODE" '
        BEGIN {
            n=split("ro.product.brand ro.product.manufacturer ro.product.model ro.product.name ro.product.device ro.build.id ro.build.type ro.build.tags ro.build.display.id ro.build.version.release ro.build.version.release_or_codename ro.build.version.codename ro.build.version.sdk ro.build.version.incremental ro.build.fingerprint", native, " ")
            split("persist.com.google.services.id android.gsf.gservicesid ro.modversion ro.lineage.version ro.lineage.build.version ro.lineage.device ro.lineage.display.version ro.lineage.releasetype ro.crdroid.version ro.crdroid.buildtype ro.evolution.version ro.evolution.build.type ro.arrow.version ro.omni.version ro.aospa.version ro.pixelexperience.version ro.pixelexperience.version.display org.pixelexperience.version org.pixelexperience.version.display org.pixelexperience.device ro.pixelos.version ro.potato.version ro.bliss.version ro.cherish.version ro.cm.version ro.corvus.version ro.derp.version ro.dotos.version ro.havoc.version persist.radio.imei persist.radio.imei1 persist.radio.imei2", legacy, " ")
            for (i in legacy) remove[legacy[i]]=1
            while ((getline k < (dir "/remove")) > 0) remove[k]=1
            close(dir "/remove")
        }
        NR==FNR {
            p=index($0,"=")
            k=substr($0,1,p-1)
            keep[tolower(k)]=1
            order[++count]=k
            expected[k]=substr($0,p+1)
            next
        }
        /^\[[^]]+\]: \[.*\]$/ {
            pos=index($0,"]: [")
            k=substr($0,2,pos-2)
            live[k]=substr($0,pos+4,length($0)-pos-4)
            seen++
            if (k in expected) next
            if (k in remove) { stale[k]=1; next }
            if (tolower(k) ~ /^persist\.sys\.xsent\.(identity\.physical_|auth\.|runtime\.)/) next
            if (k ~ /^persist\.(sys\.sentinel|xsent|sys\.XSent)\./ ||
                (tolower(k) ~ /^persist\.sys\.xsent\./ && !(tolower(k) in keep)))
                stale[k]=1
        }
        END {
            if (!seen) exit 1
            for (k in stale) print k > (dir "/stale")
            for (i=1; i<=count; i++) {
                k=order[i]
                if ("x" live[k] != "x" expected[k]) print k "=" expected[k] > (dir "/retry")
            }
            if (mode=="system") for (i=1; i<=n; i++)
                if (!length(live[native[i]])) print native[i] > (dir "/empty")
        }' "$WORK/batch" -
}

restore_empty_native_identity() {
    [ -s "$WORK/empty" ] || return 0
    while IFS= read -r key; do
        # Confirm absent fields individually before touching a native build field.
        [ -z "$(getprop "$key" 2>/dev/null)" ] || continue
        for src in "$CONFIG_DIR/native_build_identity.prop" "$MODDIR/native_build_identity.prop" \
                   "$CONFIG_DIR/original_identity.prop" "$MODDIR/original_identity.prop"; do
            [ -s "$src" ] || continue
            stock="$(awk -F= -v full="$key" -v short="${key#ro.product.}" '
                $1==full || $1==short { v[$1]=substr($0,index($0,"=")+1) }
                END { print length(v[full]) ? v[full] : v[short] }' "$src")"
            [ -n "$stock" ] || continue
            resetprop "$key" "$stock" 2>/dev/null || true
            break
        done
    done < "$WORK/empty"
}

publish_batch() {
    # Both manual paths include RAM-only helper values. System boot persistence
    # uses the files loaded by post-fs-data.sh and service.sh.
    batch_failed=0
    resetprop -n -f "$WORK/batch" 2>/dev/null || batch_failed=1
    # Android getprop is read-only. Use the root reader only on incompatible ROMs.
    check_batch getprop || check_batch resetprop || return 3
    if [ "$batch_failed" = 1 ] && [ -s "$WORK/retry" ]; then
        # Older resetprop builds may reject -n together with -f. Never replay
        # the portion that already landed, even after a nonzero exit status.
        resetprop -f "$WORK/retry" 2>/dev/null || true
        rm -f "$WORK/retry" "$WORK/stale" "$WORK/empty"
        check_batch getprop || check_batch resetprop || return 3
    fi
    failed=0
    if [ -s "$WORK/stale" ]; then
        while IFS= read -r key; do
            resetprop --delete "$key" 2>/dev/null || failed=1
        done < "$WORK/stale"
    fi
    if [ -s "$WORK/retry" ]; then
        while IFS= read -r line; do
            key="${line%%=*}"
            value="${line#*=}"
            resetprop -n "$key" "$value" 2>/dev/null || true
            if [ "$(getprop "$key" 2>/dev/null)" != "$value" ]; then
                resetprop "$key" "$value" 2>/dev/null || true
                [ "$(getprop "$key" 2>/dev/null)" = "$value" ] || failed=1
            fi
        done < "$WORK/retry"
    fi
    restore_empty_native_identity
    [ "$failed" = 0 ] || return 3
}

mirror() {
    [ -f "$1" ] || return 0
    [ ! -L "$2" ] || return 1
    cmp -s "$1" "$2" && return 0
    cp -f "$1" "$2" || return 1
    [ -n "${3:-}" ] || { chmod 0600 "$2"; return; }
    chown "$3" "$2" || true
    chmod "$4" "$2" || return 1
    chcon "u:object_r:$5:s0" "$2" 2>/dev/null || true
}

mirror_snapshot() {
    mirror "$CONFIG_PROP" /data/local/tmp/xsent_runtime.prop root:radio 0640 system_file || return 1
    mirror "$CONFIG_PROP" /data/local/tmp/XSent_runtime.prop root:radio 0640 system_file || true
    mirror "$CONFIG_PROP" /data/system/xsent_runtime.prop root:radio 0640 system_data_file || true
    if [ -d "$MODDIR" ]; then
        mirror "$CONFIG_PROP" "$MODDIR/runtime.prop" || return 1
        mirror "$CONFIG_PROP" "$MODDIR/defaults.prop" || return 1
    fi
    mirror "$CONFIG_DIR/target.txt" /data/local/tmp/xsent_targets.list root:radio 0640 system_file || true
    mirror "$CONFIG_DIR/shield_blacklist.txt" /data/local/tmp/xsent_hide.list root:root 0600 system_file || true
    if [ -s "$WORK/long_ua" ]; then
        set -- "$CONFIG_PROP" "$MODDIR/runtime.prop" "$MODDIR/defaults.prop" /data/local/tmp/xsent_runtime.prop
        for file in /data/local/tmp/XSent_runtime.prop /data/system/xsent_runtime.prop; do
            [ ! -f "$file" ] || set -- "$@" "$file"
        done
        awk '
            NR==1 { expected=$0; next }
            /^persist\.sys\.xsent\.identity\.user_agent=/ { value[FILENAME]=$0 }
            END { for (i=2; i<ARGC; i++) if (value[ARGV[i]] != expected) exit 1 }
        ' "$WORK/long_ua" "$@" || return 3
        old_ua="$(getprop persist.sys.xsent.identity.user_agent 2>/dev/null)" || return 3
        [ -z "$old_ua" ] || return 3
    fi
    return 0
}

# Use the policy from the installed module. Cache only a successful application,
# and only within this boot; a changed rule file invalidates the stamp.
apply_policy() {
    [ -s "$MODDIR/sepolicy.rule" ] || return 0
    boot=""
    IFS= read -r boot < /proc/sys/kernel/random/boot_id || true
    stamp="$CONFIG_DIR/.policy-applied"
    if [ -n "$boot" ]; then
        { printf '%s\n' "$boot"; cat "$MODDIR/sepolicy.rule"; } > "$WORK/policy" || return 1
        cmp -s "$WORK/policy" "$stamp" && return 0
    fi
    if command -v magiskpolicy >/dev/null 2>&1 && magiskpolicy --live --apply "$MODDIR/sepolicy.rule" 2>/dev/null; then
        [ -z "$boot" ] || mv -f "$WORK/policy" "$stamp"
    fi
}

# Collect helper requests in a subshell so their boot-time entry points still
# use the original binary. Deletion is separate: an empty value is not a delete.
collect_helpers() (
    XSENT_COLLECT=1
    getprop() { before_value "$1"; }
    resetprop() {
        case "${1:-}" in
            --delete) write_line "$2" >> "$WORK/remove" || exit 1; return ;;
            -n) shift ;;
        esac
        case "$#" in
            0) cat "$WORK/names" ;;
            1) getprop "$1" ;;
            2)
                case "$1" in ''|*[!a-zA-Z0-9_.-]*) exit 1 ;; esac
                case "$2" in *"$_nl"*) exit 1 ;; esac
                write_line "$1=$2" >> "$WORK/extra" || exit 1 ;;
            *) exit 1 ;;
        esac
    }
    resetprop persist.sys.xsent.runtime.mode "$XSENT_RUNTIME_MODE"
    case "${XSENT_RUNTIME_BACKEND:-}" in
        xsent|xposed) resetprop persist.sys.xsent.runtime.backend "$XSENT_RUNTIME_BACKEND" ;;
    esac
    case "${XSENT_API_LANE:-}" in
        modern|legacy) resetprop persist.sys.xsent.runtime.api_lane "$XSENT_API_LANE" ;;
    esac
    if [ "$XSENT_RUNTIME_MODE" = fast ]; then
        resetprop persist.sys.xsent.telephony_system_server off
    else
        for key in model manufacturer; do
            value="$(get_id "soc_$key")"
            resetprop "ro.soc.$key" "$value"
            resetprop "ro.vendor.soc.$key" "$value"
        done
        for key in token android_id token_hash payload; do
            resetprop --delete "persist.sys.xsent.auth.$key"
        done
        if [ -f "$WORK/signed" ]; then
            for i in 0 1 2 3 4 5 6 7 8 9; do
                resetprop --delete "persist.sys.xsent.auth.p$i"
            done
        fi
        resetprop --delete persist.radio.version
    fi
    if [ -r "$MODDIR/telephony/sim_spoof.sh" ]; then
        . "$MODDIR/telephony/sim_spoof.sh" || exit 1
        apply_sim_spoof || true
    fi
    if [ -r "$MODDIR/identifiers/device_ids.sh" ]; then
        . "$MODDIR/identifiers/device_ids.sh" || exit 1
        apply_device_identifiers || true
    fi
    if [ -r "$MODDIR/identity/device.sh" ]; then
        . "$MODDIR/identity/device.sh" || exit 1
        if [ "$XSENT_RUNTIME_MODE" = fast ]; then
            apply_identity || true
        else
            sanitize_rom_leaks "$(get_id brand)" "$(get_id product)" || true
        fi
    fi
)

prepare_snapshot || exit $?
timing snapshot
_snapshot="$(awk '/^persist\.sys\.xsent\.(identity\.|spoof_device_name=|spoof_global_android_id=)/' "$WORK/base")" || exit 1
: > "$WORK/remove" || exit 1
collect_helpers || exit 1
# Preserve the original write order, with each key only once and its final value.
awk -F= '
    !($1 in row) { order[++n]=$1 }
    { row[$1]=$0 }
    END { for (i=1; i<=n; i++) print row[order[i]] }
' "$WORK/base" "$WORK/extra" > "$WORK/batch" || exit 1
[ -s "$WORK/batch" ] || exit 1
timing helpers
publish_batch || exit $?
timing batch
if [ -r "$MODDIR/identifiers/device_ids.sh" ]; then
    . "$MODDIR/identifiers/device_ids.sh" || exit 1
    write_advertising_preferences || true
fi
[ "$XSENT_RUNTIME_MODE" != system ] || rm -f "$MODDIR/system.prop" 2>/dev/null || true

mirror_snapshot || exit $?
apply_policy || true
timing mirrors_policy

# Only apply settings after successful readback. Global writes require opt-in.
if [ "$_boot_completed" = 1 ]; then
    case "$(get_flag spoof_device_name)" in
        on|1|true|yes|On|ON|True|TRUE|Yes|YES)
            DEVICE_NAME="$(get_id marketing_name)"
            [ -n "$DEVICE_NAME" ] || DEVICE_NAME="$(get_id tech_model)"
            if [ -n "$DEVICE_NAME" ] && [ "$(settings get global device_name 2>/dev/null)" != "$DEVICE_NAME" ]; then
                settings put global device_name "$DEVICE_NAME" 2>/dev/null || true
                settings put secure bluetooth_name "$DEVICE_NAME" 2>/dev/null || true
                settings put global bluetooth_name "$DEVICE_NAME" 2>/dev/null || true
                settings put global synced_device_name "$DEVICE_NAME" 2>/dev/null || true
                settings put global market_name "$DEVICE_NAME" 2>/dev/null || true
                settings put system device_name "$DEVICE_NAME" 2>/dev/null || true
            fi ;;
    esac
    case "$(get_flag spoof_global_android_id)" in
        on|1|true|yes|On|ON|True|TRUE|Yes|YES)
            ANDROID_ID="$(get_id android_id)"
            if [ -n "$ANDROID_ID" ] && [ "$(settings get secure android_id 2>/dev/null)" != "$ANDROID_ID" ]; then
                for ns in secure global system; do
                    settings put "$ns" android_id "$ANDROID_ID" 2>/dev/null || true
                done
            fi
            if [ "$XSENT_RUNTIME_MODE" = system ] && [ -n "$ANDROID_ID" ] && [ -f "$CONFIG_DIR/target.txt" ] && [ -f /data/system/users/0/settings_ssaid.xml ]; then
                # Never edit Android binary XML.
                if head -c 5 /data/system/users/0/settings_ssaid.xml 2>/dev/null | grep -q '<?xml'; then
                    while IFS= read -r pkg || [ -n "$pkg" ]; do
                        [ -n "$pkg" ] || continue
                        esc_pkg="$(printf '%s' "$pkg" | sed 's/\./\\./g')"
                        sed -i "s/value=\"[^\"]*\" package=\"$esc_pkg\"/value=\"$ANDROID_ID\" package=\"$pkg\"/g" /data/system/users/0/settings_ssaid.xml 2>/dev/null || true
                    done < "$CONFIG_DIR/target.txt"
                fi
            fi ;;
    esac
fi
timing settings
exit 0
