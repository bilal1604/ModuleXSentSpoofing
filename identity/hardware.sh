#!/system/bin/sh
# XSent Spoof Identity - Hardware Labels & Safe Boundaries Engine

apply_hardware() {
    MODEL="$(get_id tech_model)"
    [ -z "$MODEL" ] && MODEL="$(get_id model)"
    DEVICE="$(get_id device)"
    INCREMENTAL="$(get_id incremental)"
    BOOTLOADER="$(get_id bootloader)"
    BASEBAND="$(get_id baseband)"

    [ -z "$BOOTLOADER" ] && [ -n "$MODEL" ] && BOOTLOADER="${MODEL}_${INCREMENTAL:-BOOTLOADER}"
    [ -z "$BASEBAND" ] && [ -n "$DEVICE" ] && BASEBAND="${DEVICE}_GEN_PACK-1.${INCREMENTAL:-240106}"

    if [ -n "$BOOTLOADER" ]; then
        resetprop -n ro.bootloader "$BOOTLOADER" 2>/dev/null || resetprop ro.bootloader "$BOOTLOADER" 2>/dev/null || true
        resetprop -n ro.boot.bootloader "$BOOTLOADER" 2>/dev/null || resetprop ro.boot.bootloader "$BOOTLOADER" 2>/dev/null || true
        resetprop -n ro.build.bootloader "$BOOTLOADER" 2>/dev/null || resetprop ro.build.bootloader "$BOOTLOADER" 2>/dev/null || true
        resetprop -n sys.bootloader "$BOOTLOADER" 2>/dev/null || resetprop sys.bootloader "$BOOTLOADER" 2>/dev/null || true
        resetprop -n gsm.version.bootloader "$BOOTLOADER" 2>/dev/null || resetprop gsm.version.bootloader "$BOOTLOADER" 2>/dev/null || true
    fi

    # Purge stale persistent radio version left by prior builds/profiles
    resetprop --delete persist.radio.version 2>/dev/null || true

    if [ -n "$BASEBAND" ]; then
        resetprop -n ro.boot.radio "$BASEBAND" 2>/dev/null || resetprop ro.boot.radio "$BASEBAND" 2>/dev/null || true
        resetprop -n ro.boot.baseband "$BASEBAND" 2>/dev/null || resetprop ro.boot.baseband "$BASEBAND" 2>/dev/null || true
        resetprop -n ro.baseband "$BASEBAND" 2>/dev/null || resetprop ro.baseband "$BASEBAND" 2>/dev/null || true
        # Do NOT overwrite live RIL/modem props (gsm.version.baseband*,
        # gsm.baseband.version, persist.radio.version, ril.baseband.version)
        # globally to prevent SIM/RIL/IMS registration failures across SoCs.
        # Scoped apps receive spoofed baseband per-process via XSentModule.
    fi
}
