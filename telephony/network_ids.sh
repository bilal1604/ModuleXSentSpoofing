#!/system/bin/sh
# XSent Spoof Telephony - Network & Device IDs Engine

apply_network_ids() {
    GSF_ID="$(get_id gsf_id)"
    WIFI_MAC="$(get_id wifi_mac)"
    BT_MAC="$(get_id bt_mac)"
    ADVERTISING_ID="$(get_id advertising_id)"
    APP_SET_ID="$(get_id app_set_id)"
    WIDEVINE_ID="$(get_id widevine_id)"
    USER_AGENT="$(get_id user_agent)"
    ANDROID_ID="$(get_id android_id)"

    [ -n "$GSF_ID" ] && resetprop persist.sys.xsent.identity.gsf_id "$GSF_ID" 2>/dev/null
    [ -n "$WIFI_MAC" ] && resetprop persist.sys.xsent.identity.wifi_mac "$WIFI_MAC" 2>/dev/null
    [ -n "$BT_MAC" ] && resetprop persist.sys.xsent.identity.bt_mac "$BT_MAC" 2>/dev/null
    [ -n "$ADVERTISING_ID" ] && resetprop persist.sys.xsent.identity.advertising_id "$ADVERTISING_ID" 2>/dev/null
    [ -n "$APP_SET_ID" ] && resetprop persist.sys.xsent.identity.app_set_id "$APP_SET_ID" 2>/dev/null
    [ -n "$WIDEVINE_ID" ] && resetprop persist.sys.xsent.identity.widevine_id "$WIDEVINE_ID" 2>/dev/null
    [ -n "$USER_AGENT" ] && resetprop persist.sys.xsent.identity.user_agent "$USER_AGENT" 2>/dev/null

    # Global android_id / bluetooth_address writes are OFF by default. Both are
    # visible to every app (not just scoped targets), churn Google account /
    # Bluetooth pairing on modern Android, and are redundant with the
    # per-process XSentModule hooks (android_id, bluetooth_address). Opt in with
    # persist.sys.xsent.spoof_global_android_id=on (A1 in IDENTITY_LEAK_TASKS.md).
    case "$(resetprop persist.sys.xsent.spoof_global_android_id 2>/dev/null)" in
        on|1|true|yes|On|ON|True|TRUE|Yes|YES)
            if [ -n "$ANDROID_ID" ]; then
                if [ "$(settings get secure android_id 2>/dev/null)" != "$ANDROID_ID" ]; then
                    settings put secure android_id "$ANDROID_ID" 2>/dev/null || true
                fi
            fi
            # Bluetooth MAC injection (replaces physical Xiaomi/OEM OUI)
            if [ -n "$BT_MAC" ]; then
                if [ "$(settings get secure bluetooth_address 2>/dev/null)" != "$BT_MAC" ]; then
                    settings put secure bluetooth_address "$BT_MAC" 2>/dev/null || true
                fi
            fi
            ;;
    esac

    # Note: Do NOT run `ip link set dev wlan0 down/address/up` here.
    # Forcing wlan0 down behind wpa_supplicant/WifiClientModeImpl breaks
    # Qualcomm qcacld association and conflicts with Android per-SSID
    # randomized MAC. Wi-Fi MAC is spoofed per-process via XSentModule
    # using persist.sys.xsent.identity.wifi_mac.

    # Align physical WindowManager size & density ONLY when Support Module
    # "Display Resolution & DPI" (persist.sys.xsent.spoof_display_size) is ON.
    # When OFF, reset any override so the screen stays at physical device defaults.
    SPOOF_DISPLAY="$(resetprop persist.sys.xsent.spoof_display_size 2>/dev/null)"
    case "$SPOOF_DISPLAY" in
        on|1|true|yes)
            DISP_W="$(get_id display_width)"
            DISP_H="$(get_id display_height)"
            DISP_DPI="$(get_id density_dpi)"
            if [ -n "$DISP_W" ] && [ -n "$DISP_H" ] && [ "$DISP_W" -gt 0 ] 2>/dev/null && [ "$DISP_H" -gt 0 ] 2>/dev/null; then
                _WANT_SIZE="${DISP_W}x${DISP_H}"
                _CUR_SIZE="$(wm size 2>/dev/null | awk '/Override size:/{print $3}')"
                [ -z "$_CUR_SIZE" ] && _CUR_SIZE="$(wm size 2>/dev/null | awk '/Physical size:/{print $3}')"
                if [ "$_CUR_SIZE" != "$_WANT_SIZE" ]; then
                    wm size "$_WANT_SIZE" 2>/dev/null || true
                fi
            fi
            if [ -n "$DISP_DPI" ] && [ "$DISP_DPI" -gt 0 ] 2>/dev/null; then
                _CUR_DPI="$(wm density 2>/dev/null | awk '/Override density:/{print $3}')"
                [ -z "$_CUR_DPI" ] && _CUR_DPI="$(wm density 2>/dev/null | awk '/Physical density:/{print $3}')"
                if [ "$_CUR_DPI" != "$DISP_DPI" ]; then
                    wm density "$DISP_DPI" 2>/dev/null || true
                fi
            fi
            ;;
        *)
            if wm size 2>/dev/null | grep -q 'Override size:'; then
                wm size reset 2>/dev/null || true
            fi
            if wm density 2>/dev/null | grep -q 'Override density:'; then
                wm density reset 2>/dev/null || true
            fi
            ;;
    esac

    # Device Name
    MODEL="$(get_id tech_model)"
    [ -z "$MODEL" ] && MODEL="$(get_id model)"
    MARKETING="$(get_id marketing_name)"
    [ -z "$MARKETING" ] && MARKETING="$(get_id marketing)"
    DEVICE_NAME="${MARKETING:-$MODEL}"
    if [ -n "$DEVICE_NAME" ]; then
        # The private XSent prop is always published (hook layer reads it).
        resetprop persist.sys.xsent.identity.device_name "$DEVICE_NAME" 2>/dev/null || true
        # Global device_name/bluetooth_name writes are OFF by default (visible to
        # every app). XSentModule spoofs these per target process. Opt in with
        # persist.sys.xsent.spoof_device_name=on (A2 in IDENTITY_LEAK_TASKS.md).
        case "$(resetprop persist.sys.xsent.spoof_device_name 2>/dev/null)" in
            on|1|true|yes|On|ON|True|TRUE|Yes|YES)
                if [ "$(settings get global device_name 2>/dev/null)" != "$DEVICE_NAME" ]; then
                    settings put global device_name "$DEVICE_NAME" 2>/dev/null || true
                    settings put secure bluetooth_name "$DEVICE_NAME" 2>/dev/null || true
                    settings put global bluetooth_name "$DEVICE_NAME" 2>/dev/null || true
                fi
                ;;
        esac
    fi
}