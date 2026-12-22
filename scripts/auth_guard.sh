#!/system/bin/sh

# Boot-time authorization guard. The manager writes this lease only after the
# token has been accepted by the XSent server. Raw bearer tokens never enter
# system properties or module scripts.

xsent_auth_value() {
    key="$1"
    file="$2"
    sed -n "s/^${key}=//p" "$file" 2>/dev/null | tail -n 1
}

xsent_invalidate_auth() {
    config_dir="$1"
    module_dir="$2"
    resetprop persist.sys.xsent.auth_valid 0 2>/dev/null || true
    for key in android_id token token_hash verified_at_ms expires_at_ms payload signature alg public_key p0 p1 p2 p3 p4 p5 p6 p7 p8 p9; do
        resetprop --delete "persist.sys.xsent.auth.$key" 2>/dev/null || true
    done
    for prop_file in \
        "$config_dir/system.prop" \
        "$module_dir/runtime.prop" \
        "$module_dir/defaults.prop" \
        /data/local/tmp/xsent_runtime.prop \
        /data/local/tmp/XSent_runtime.prop \
        /data/system/xsent_runtime.prop; do
        [ -f "$prop_file" ] || continue
        sed -i '/^[pP][eE][rR][sS][iI][sS][tT]\.[sS][yY][sS]\.[xX][sS][eE][nN][tT]\.auth/d' "$prop_file" 2>/dev/null || true
        printf '%s\n' 'persist.sys.xsent.auth_valid=0' >> "$prop_file"
    done
}

xsent_publish_payload_chunks() {
    _payload="$1"
    for _i in 0 1 2 3 4 5 6 7 8 9; do
        resetprop --delete "persist.sys.xsent.auth.p${_i}" 2>/dev/null || true
    done
    [ -n "$_payload" ] || return 0
    _idx=0
    _pos=1
    _len="${#_payload}"
    while [ "$_pos" -le "$_len" ] && [ "$_idx" -lt 10 ]; do
        _end=$((_pos + 79))
        _chunk="$(printf '%s' "$_payload" | cut -c "${_pos}-${_end}")"
        [ -n "$_chunk" ] || break
        resetprop "persist.sys.xsent.auth.p${_idx}" "$_chunk" 2>/dev/null || true
        _pos=$((_pos + 80))
        _idx=$((_idx + 1))
    done
}

xsent_write_payload_chunks() {
    _payload="$1"
    [ -n "$_payload" ] || return 0
    _idx=0
    _pos=1
    _len="${#_payload}"
    while [ "$_pos" -le "$_len" ] && [ "$_idx" -lt 10 ]; do
        _end=$((_pos + 79))
        _chunk="$(printf '%s' "$_payload" | cut -c "${_pos}-${_end}")"
        [ -n "$_chunk" ] || break
        printf 'persist.sys.xsent.auth.p%s=%s\n' "$_idx" "$_chunk"
        _pos=$((_pos + 80))
        _idx=$((_idx + 1))
    done
}

xsent_publish_auth() {
    config_dir="$1"
    module_dir="$2"
    android_id="$3"
    token_hash="$4"
    verified_at_ms="$5"
    expires_at_ms="$6"
    payload="$7"
    signature="$8"
    alg="$9"
    public_key="${10}"

    resetprop persist.sys.xsent.auth_valid 1 2>/dev/null || true
    # Never expose raw token, physical android_id, or token_hash as standalone global properties.
    resetprop --delete persist.sys.xsent.auth.token 2>/dev/null || true
    resetprop --delete persist.sys.xsent.auth.android_id 2>/dev/null || true
    resetprop --delete persist.sys.xsent.auth.token_hash 2>/dev/null || true
    resetprop --delete persist.sys.xsent.auth.payload 2>/dev/null || true
    resetprop persist.sys.xsent.auth.verified_at_ms "$verified_at_ms" 2>/dev/null || true
    resetprop persist.sys.xsent.auth.expires_at_ms "$expires_at_ms" 2>/dev/null || true
    [ -n "$alg" ] && resetprop persist.sys.xsent.auth.alg "$alg" 2>/dev/null || true
    [ -n "$public_key" ] && resetprop persist.sys.xsent.auth.public_key "$public_key" 2>/dev/null || true
    [ -n "$signature" ] && resetprop persist.sys.xsent.auth.signature "$signature" 2>/dev/null || true
    xsent_publish_payload_chunks "$payload"

    for prop_file in \
        "$config_dir/system.prop" \
        "$module_dir/runtime.prop" \
        "$module_dir/defaults.prop" \
        /data/local/tmp/xsent_runtime.prop \
        /data/local/tmp/XSent_runtime.prop \
        /data/system/xsent_runtime.prop; do
        [ -f "$prop_file" ] || continue
        sed -i '/^[pP][eE][rR][sS][iI][sS][tT]\.[sS][yY][sS]\.[xX][sS][eE][nN][tT]\.auth/d' "$prop_file" 2>/dev/null || true
        {
            printf '%s\n' 'persist.sys.xsent.auth_valid=1'
            printf 'persist.sys.xsent.auth.verified_at_ms=%s\n' "$verified_at_ms"
            printf 'persist.sys.xsent.auth.expires_at_ms=%s\n' "$expires_at_ms"
            [ -n "$alg" ] && printf 'persist.sys.xsent.auth.alg=%s\n' "$alg"
            [ -n "$public_key" ] && printf 'persist.sys.xsent.auth.public_key=%s\n' "$public_key"
            [ -n "$signature" ] && printf 'persist.sys.xsent.auth.signature=%s\n' "$signature"
            [ -n "$payload" ] && printf 'persist.sys.xsent.auth.payload=%s\n' "$payload"
            xsent_write_payload_chunks "$payload"
        } >> "$prop_file"
    done
}

xsent_require_auth() {
    config_dir="$1"
    module_dir="$2"
    lease="$config_dir/auth.lease"

    [ -s "$lease" ] || {
        xsent_invalidate_auth "$config_dir" "$module_dir"
        return 1
    }

    android_id="$(xsent_auth_value android_id "$lease")"
    token_hash="$(xsent_auth_value token_hash "$lease")"
    verified_at_ms="$(xsent_auth_value verified_at_ms "$lease")"
    expires_at_ms="$(xsent_auth_value expires_at_ms "$lease")"
    payload="$(xsent_auth_value payload "$lease")"
    signature="$(xsent_auth_value signature "$lease")"
    alg="$(xsent_auth_value alg "$lease")"
    public_key="$(xsent_auth_value public_key "$lease")"

    if [ -z "$android_id" ] || [ -z "$token_hash" ] || [ -z "$expires_at_ms" ] || [ -z "$payload" ] || [ -z "$signature" ]; then
        xsent_invalidate_auth "$config_dir" "$module_dir"
        return 1
    fi

    case "$expires_at_ms" in
        ''|*[!0-9]*)
            xsent_invalidate_auth "$config_dir" "$module_dir"
            return 1
            ;;
    esac

    now_s="$(date +%s 2>/dev/null || echo 0)"
    exp_s=$((expires_at_ms / 1000))
    if [ "$now_s" -gt 0 ] && [ "$exp_s" -gt 0 ] && [ "$now_s" -gt "$exp_s" ]; then
        xsent_invalidate_auth "$config_dir" "$module_dir"
        return 1
    fi

    # Note: auth.lease binds to Settings.Secure.ANDROID_ID (16-hex), NEVER ro.serialno.
    # Comparing ro.serialno against android_id previously invalidated every valid lease on boot.

    xsent_publish_auth \
        "$config_dir" \
        "$module_dir" \
        "$android_id" \
        "$token_hash" \
        "$verified_at_ms" \
        "$expires_at_ms" \
        "$payload" \
        "$signature" \
        "$alg" \
        "$public_key"
    return 0
}
