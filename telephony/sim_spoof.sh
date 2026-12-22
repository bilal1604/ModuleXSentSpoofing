#!/system/bin/sh
# XSent Spoof Telephony - SIM & Carrier Spoofing Engine (RIL-Safe Mode)
#
# Publishes all spoofed IMEI/MEID/IMEISV/IMSI/SIM/Carrier values strictly under
# persist.sys.xsent.identity.* so XSentModule & standalone_entry.cpp deliver
# them per-process to scoped target apps.
#
# Live RIL/modem global properties (gsm.sim.state*, gsm.sim.operator.*,
# gsm.operator.*, persist.radio.*, persist.vendor.radio.*, ril.*) are
# intentionally NOT modified globally: mutating them causes SIM card
# "No SIM" / unreadable SIM bugs, CarrierConfig/IMS mismatches, and
# WifiCountryCode 5GHz regulatory lockouts across Qualcomm/MTK/Exynos ROMs.

apply_sim_spoof() {
    # Purge any legacy physical SIM operator properties so real MCC/MNC never leaks via getprop
    for slot in 0 1; do
        resetprop --delete "persist.sys.xsent.identity.physical_sim_operator$slot" 2>/dev/null || true
    done

    IMEI1="$(get_id imei1)"
    IMEI2="$(get_id imei2)"
    MEID1="$(get_id meid1)"
    [ -z "$MEID1" ] && MEID1="$(get_id meid)"
    MEID2="$(get_id meid2)"
    IMEISV1="$(get_id imeisv1)"
    IMEISV2="$(get_id imeisv2)"

    [ -n "$IMEI1" ] && resetprop persist.sys.xsent.identity.imei1 "$IMEI1" 2>/dev/null || true
    [ -n "$IMEI2" ] && resetprop persist.sys.xsent.identity.imei2 "$IMEI2" 2>/dev/null || true
    if [ -n "$MEID1" ]; then
        resetprop persist.sys.xsent.identity.meid "$MEID1" 2>/dev/null || true
        resetprop persist.sys.xsent.identity.meid1 "$MEID1" 2>/dev/null || true
    fi
    [ -n "$MEID2" ] && resetprop persist.sys.xsent.identity.meid2 "$MEID2" 2>/dev/null || true
    [ -n "$IMEISV1" ] && resetprop persist.sys.xsent.identity.imeisv1 "$IMEISV1" 2>/dev/null || true
    [ -n "$IMEISV2" ] && resetprop persist.sys.xsent.identity.imeisv2 "$IMEISV2" 2>/dev/null || true

    # SIM / Telephony profile metadata (per-process only)
    IMSI="$(get_id imsi)"
    IMSI2="$(get_id imsi2)"
    SIM_SERIAL="$(get_id sim_serial)"
    SIM_SERIAL2="$(get_id sim_serial2)"
    PHONE_NUMBER="$(get_id phone_number)"
    PHONE_NUMBER2="$(get_id phone_number2)"
    SIM_OPERATOR="$(get_id sim_operator)"
    SIM_OPERATOR_NAME="$(get_id sim_operator_name)"
    SIM_OPERATOR2="$(get_id sim_operator2)"
    SIM_OPERATOR_NAME2="$(get_id sim_operator_name2)"
    SIM_COUNTRY="$(get_id sim_country)"
    # Leave SIM_COUNTRY empty when unset instead of hardcoding "id"

    # No runtime reader needs a full registry dump. Keep the legacy diagnostic
    # available for explicit requests after telephony has started.
    _booted="$(getprop sys.boot_completed 2>/dev/null)"
    if [ "$_booted" = 1 ] && [ "${XSENT_PROBE_SIM_PRESENT:-0}" = 1 ]; then
        _SIM_PRESENT=0
        _PHYS_STATE="$(dumpsys telephony.registry 2>/dev/null | grep -E 'mSimState=|simState=|mVoiceRegState=|mDataRegState=' | head -n 8)"
        case "$_PHYS_STATE" in
            *READY*|*LOADED*|*mSimState=5*|*mSimState=10*|*IN_SERVICE*) _SIM_PRESENT=1 ;;
        esac
        resetprop persist.sys.xsent.sim_present "$_SIM_PRESENT" 2>/dev/null || true
    fi

    [ -n "$IMSI" ] && resetprop persist.sys.xsent.identity.imsi "$IMSI" 2>/dev/null || true
    [ -n "$SIM_SERIAL" ] && resetprop persist.sys.xsent.identity.sim_serial "$SIM_SERIAL" 2>/dev/null || true
    [ -n "$PHONE_NUMBER" ] && resetprop persist.sys.xsent.identity.phone_number "$PHONE_NUMBER" 2>/dev/null || true
    [ -n "$IMSI2" ] && resetprop persist.sys.xsent.identity.imsi2 "$IMSI2" 2>/dev/null || true
    [ -n "$SIM_SERIAL2" ] && resetprop persist.sys.xsent.identity.sim_serial2 "$SIM_SERIAL2" 2>/dev/null || true
    [ -n "$PHONE_NUMBER2" ] && resetprop persist.sys.xsent.identity.phone_number2 "$PHONE_NUMBER2" 2>/dev/null || true
    [ -n "$SIM_OPERATOR" ] && resetprop persist.sys.xsent.identity.sim_operator "$SIM_OPERATOR" 2>/dev/null || true
    [ -n "$SIM_OPERATOR_NAME" ] && resetprop persist.sys.xsent.identity.sim_operator_name "$SIM_OPERATOR_NAME" 2>/dev/null || true
    [ -n "$SIM_OPERATOR2" ] && resetprop persist.sys.xsent.identity.sim_operator2 "$SIM_OPERATOR2" 2>/dev/null || true
    [ -n "$SIM_OPERATOR_NAME2" ] && resetprop persist.sys.xsent.identity.sim_operator_name2 "$SIM_OPERATOR_NAME2" 2>/dev/null || true
    [ -n "$SIM_COUNTRY" ] && resetprop persist.sys.xsent.identity.sim_country "$SIM_COUNTRY" 2>/dev/null || true

    # Legacy telephony readers (DevCheck, older ROM settings panels and a few
    # vendor services) do not consult the XSent namespace. Mirror only the
    # identity-number fields after Android is fully booted, matching the
    # proven Sentinel 3.2 behavior. Never do this from post-fs-data: RIL and
    # CarrierConfig are not ready there and global SIM rewrites can bootloop or
    # leave the phone in a No-SIM state. Operator/state properties remain
    # process-scoped because changing them globally breaks IMS/regulatory
    # handling on real modems.
    if [ "$_booted" = "1" ]; then
        legacy_spoof() {
            [ -n "$2" ] || return 0
            resetprop -n "$1" "$2" 2>/dev/null || resetprop "$1" "$2" 2>/dev/null || true
        }
        # Fast previously deleted these three persistent keys immediately
        # after the helper returned. Avoid writing them in the first place.
        if [ "${XSENT_RUNTIME_MODE:-}" != fast ]; then
            legacy_spoof persist.radio.imei "$IMEI1"
            legacy_spoof persist.radio.imei1 "$IMEI1"
            legacy_spoof persist.radio.imei2 "$IMEI2"
        fi
        legacy_spoof gsm.sim.imei "$IMEI1"
        legacy_spoof gsm.sim.imei1 "$IMEI1"
        legacy_spoof ril.imei "$IMEI1"
        legacy_spoof ril.imei1 "$IMEI1"
        legacy_spoof gsm.sim.imei2 "$IMEI2"
        legacy_spoof ril.imei2 "$IMEI2"
        legacy_spoof ril.meid "$MEID1"
        legacy_spoof ril.meid1 "$MEID1"
        legacy_spoof ril.imeisv "$IMEISV1"
        legacy_spoof ril.imeisv1 "$IMEISV1"
        legacy_spoof ril.imeisv2 "$IMEISV2"
    fi
}
