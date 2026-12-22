#!/system/bin/sh
# XSent Spoof Identity - Device & Treble Partition Engine

apply_identity() {
    BRAND="$(get_id brand)"
    MANUFACTURER="$(get_id manufacturer)"
    [ -z "$MANUFACTURER" ] && MANUFACTURER="$BRAND"
    MODEL="$(get_id tech_model)"
    [ -z "$MODEL" ] && MODEL="$(get_id model)"
    PRODUCT="$(get_id product)"
    DEVICE="$(get_id device)"
    BOARD="$(get_id board)"
    PLATFORM="$(get_id platform)"
    [ -z "$PLATFORM" ] && PLATFORM="$BOARD"
    SOC_MODEL="$(get_id soc_model)"
    [ -z "$SOC_MODEL" ] && SOC_MODEL="$(printf '%s' "$PLATFORM" | tr '[:lower:]' '[:upper:]')"
    SOC_MANUFACTURER="$(get_id soc_manufacturer)"
    FINGERPRINT="$(get_id fingerprint)"
    BUILD_ID="$(get_id build_id)"
    DISPLAY_ID="$(get_id display_id)"
    [ -z "$DISPLAY_ID" ] && DISPLAY_ID="$BUILD_ID"
    INCREMENTAL="$(get_id incremental)"
    OS_VERSION="$(get_id os)"
    [ -z "$OS_VERSION" ] && OS_VERSION="$(get_id release)"
    SDK_VERSION="$(get_id sdk)"
    SECURITY_PATCH="$(get_id security_patch)"
    MARKETING="$(get_id marketing_name)"
    [ -z "$MARKETING" ] && MARKETING="$(get_id marketing)"
    SERIAL="$(get_id serial)"

    [ -z "$MODEL" ] && [ -z "$FINGERPRINT" ] && return 0

    [ -n "$BRAND" ] && resetprop ro.product.brand "$BRAND" 2>/dev/null
    [ -n "$MANUFACTURER" ] && resetprop ro.product.manufacturer "$MANUFACTURER" 2>/dev/null
    [ -n "$MODEL" ] && resetprop ro.product.model "$MODEL" 2>/dev/null
    [ -n "$PRODUCT" ] && resetprop ro.product.name "$PRODUCT" 2>/dev/null
    [ -n "$DEVICE" ] && resetprop ro.product.device "$DEVICE" 2>/dev/null
    [ -n "$BOARD" ] && resetprop ro.product.board "$BOARD" 2>/dev/null
    # SoC properties are safe identity surfaces. ro.board.platform/ro.hardware
    # remain physical globally because changing them can select the wrong HAL.
    [ -n "$SOC_MODEL" ] && resetprop ro.soc.model "$SOC_MODEL" 2>/dev/null
    [ -n "$SOC_MODEL" ] && resetprop ro.vendor.soc.model "$SOC_MODEL" 2>/dev/null
    [ -n "$SOC_MANUFACTURER" ] && resetprop ro.soc.manufacturer "$SOC_MANUFACTURER" 2>/dev/null
    [ -n "$SOC_MANUFACTURER" ] && resetprop ro.vendor.soc.manufacturer "$SOC_MANUFACTURER" 2>/dev/null
    [ -n "$DEVICE" ] && resetprop ro.build.product "$DEVICE" 2>/dev/null
    if [ -n "$MARKETING" ]; then
        resetprop ro.product.marketname "$MARKETING" 2>/dev/null
        resetprop ro.config.marketing_name "$MARKETING" 2>/dev/null
        # Only invoke `settings put` after Android has booted and if the value actually changed;
        # each call spawns a full app_process JVM which fails/stalls before system_server is up.
        # Global settings device_name/bluetooth_name writes are OFF by default
        # (visible to every app, not just scoped targets). XSentModule spoofs
        # these per target process. Opt in with
        # persist.sys.xsent.spoof_device_name=on (A2 in IDENTITY_LEAK_TASKS.md).
        case "$([ "${XSENT_COLLECT:-0}" != 1 ] && resetprop persist.sys.xsent.spoof_device_name 2>/dev/null)" in
            on|1|true|yes|On|ON|True|TRUE|Yes|YES)
                if [ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ] && [ "$(settings get global device_name 2>/dev/null)" != "$MARKETING" ]; then
                    settings put global device_name "$MARKETING" 2>/dev/null || true
                    settings put secure bluetooth_name "$MARKETING" 2>/dev/null || true
                    settings put global bluetooth_name "$MARKETING" 2>/dev/null || true
                    settings put global synced_device_name "$MARKETING" 2>/dev/null || true
                    settings put global market_name "$MARKETING" 2>/dev/null || true
                    settings put system device_name "$MARKETING" 2>/dev/null || true
                fi
                ;;
        esac
    fi

    if [ -n "$SERIAL" ]; then
        resetprop -n ro.serialno "$SERIAL" 2>/dev/null || resetprop ro.serialno "$SERIAL" 2>/dev/null || true
        resetprop -n ro.boot.serialno "$SERIAL" 2>/dev/null || resetprop ro.boot.serialno "$SERIAL" 2>/dev/null || true
        resetprop -n ro.hardware.serialno "$SERIAL" 2>/dev/null || resetprop ro.hardware.serialno "$SERIAL" 2>/dev/null || true
    fi

    # Treble Partitions (include bootimage + ro.<P>.build.product so physical codename never leaks)
    for P in system vendor product odm system_ext vendor_dlkm system_dlkm bootimage; do
        [ -n "$BRAND" ] && resetprop "ro.product.${P}.brand" "$BRAND" 2>/dev/null
        [ -n "$MANUFACTURER" ] && resetprop "ro.product.${P}.manufacturer" "$MANUFACTURER" 2>/dev/null
        [ -n "$MODEL" ] && resetprop "ro.product.${P}.model" "$MODEL" 2>/dev/null
        [ -n "$PRODUCT" ] && resetprop "ro.product.${P}.name" "$PRODUCT" 2>/dev/null
        [ -n "$DEVICE" ] && resetprop "ro.product.${P}.device" "$DEVICE" 2>/dev/null
        [ -n "$DEVICE" ] && resetprop "ro.${P}.build.product" "$DEVICE" 2>/dev/null
        [ -n "$BOARD" ] && resetprop "ro.product.${P}.board" "$BOARD" 2>/dev/null
        [ -n "$FINGERPRINT" ] && resetprop "ro.${P}.build.fingerprint" "$FINGERPRINT" 2>/dev/null
        [ -n "$BUILD_ID" ] && resetprop "ro.${P}.build.id" "$BUILD_ID" 2>/dev/null
        [ -n "$DISPLAY_ID" ] && resetprop "ro.${P}.build.display.id" "$DISPLAY_ID" 2>/dev/null
        [ -n "$INCREMENTAL" ] && resetprop "ro.${P}.build.version.incremental" "$INCREMENTAL" 2>/dev/null
        resetprop "ro.${P}.build.tags" "release-keys" 2>/dev/null
        resetprop "ro.${P}.build.type" "user" 2>/dev/null
    done

    # Vendor/USB/Camera/SKU hardware strings that often leak physical model/codename (e.g. Redmi Note 8 / ginkgo)
    if [ -n "$DEVICE" ] && [ -n "$(resetprop ro.boot.product.hardware.sku 2>/dev/null)" ]; then
        resetprop ro.boot.product.hardware.sku "$DEVICE" 2>/dev/null || true
    fi
    if [ -n "$MODEL" ]; then
        [ -n "$(resetprop persist.vendor.camera.model 2>/dev/null)" ] && resetprop persist.vendor.camera.model "$MODEL" 2>/dev/null || true
        [ -n "$(resetprop vendor.usb.product_string 2>/dev/null)" ] && resetprop vendor.usb.product_string "${MARKETING:-$MODEL}" 2>/dev/null || true
    fi

    # System & Vendor product namespaces
    [ -n "$BRAND" ] && resetprop ro.system.product.brand "$BRAND" 2>/dev/null
    [ -n "$MANUFACTURER" ] && resetprop ro.system.product.manufacturer "$MANUFACTURER" 2>/dev/null
    [ -n "$MODEL" ] && resetprop ro.system.product.model "$MODEL" 2>/dev/null
    [ -n "$PRODUCT" ] && resetprop ro.system.product.name "$PRODUCT" 2>/dev/null
    [ -n "$DEVICE" ] && resetprop ro.system.product.device "$DEVICE" 2>/dev/null

    [ -n "$BRAND" ] && resetprop ro.vendor.product.brand "$BRAND" 2>/dev/null
    [ -n "$MANUFACTURER" ] && resetprop ro.vendor.product.manufacturer "$MANUFACTURER" 2>/dev/null
    [ -n "$MODEL" ] && resetprop ro.vendor.product.model "$MODEL" 2>/dev/null
    [ -n "$PRODUCT" ] && resetprop ro.vendor.product.name "$PRODUCT" 2>/dev/null
    [ -n "$DEVICE" ] && resetprop ro.vendor.product.device "$DEVICE" 2>/dev/null

    if [ -n "$FINGERPRINT" ]; then
        resetprop ro.build.fingerprint "$FINGERPRINT" 2>/dev/null
        resetprop ro.product.build.fingerprint "$FINGERPRINT" 2>/dev/null
        for P in bootimage; do
            resetprop "ro.${P}.build.fingerprint" "$FINGERPRINT" 2>/dev/null
        done
    fi

    [ -n "$BUILD_ID" ] && resetprop ro.build.id "$BUILD_ID" 2>/dev/null
    [ -n "$DISPLAY_ID" ] && resetprop ro.build.display.id "$DISPLAY_ID" 2>/dev/null
    if [ -n "$SECURITY_PATCH" ]; then
        resetprop ro.build.version.security_patch "$SECURITY_PATCH" 2>/dev/null
        resetprop ro.vendor.build.security_patch "$SECURITY_PATCH" 2>/dev/null
        resetprop ro.system.build.version.security_patch "$SECURITY_PATCH" 2>/dev/null
    fi
    FIRST_API="$(get_id first_api_level)"
    if [ -n "$FIRST_API" ]; then
        resetprop ro.product.first_api_level "$FIRST_API" 2>/dev/null
        resetprop ro.build.version.first_api_level "$FIRST_API" 2>/dev/null
    fi
    resetprop ro.build.tags "release-keys" 2>/dev/null
    resetprop ro.build.type "user" 2>/dev/null

    # Replace custom ROM / Docker build metadata (e.g. ro.build.user=root, hex container host)
    case "$(printf '%s' "$BRAND" | tr '[:upper:]' '[:lower:]')" in
        samsung)
            resetprop ro.build.user "dpi" 2>/dev/null || true
            resetprop ro.build.host "SWDK4812" 2>/dev/null || true
            ;;
        google)
            resetprop ro.build.user "android-build" 2>/dev/null || true
            resetprop ro.build.host "abfarm-release-2004-0092" 2>/dev/null || true
            ;;
        xiaomi|poco|redmi)
            resetprop ro.build.user "builder" 2>/dev/null || true
            resetprop ro.build.host "pangu-build-component-system" 2>/dev/null || true
            ;;
        *)
            resetprop ro.build.user "android-build" 2>/dev/null || true
            resetprop ro.build.host "build-server-01" 2>/dev/null || true
            ;;
    esac

    if [ -n "$PRODUCT" ] && [ -n "$OS_VERSION" ] && [ -n "$BUILD_ID" ] && [ -n "$INCREMENTAL" ]; then
        resetprop ro.build.description "$PRODUCT-user $OS_VERSION $BUILD_ID $INCREMENTAL release-keys" 2>/dev/null
    fi

    # OS release and SDK_INT must NEVER be changed globally: Treble HALs, SystemUI,
    # and system_server depend on the physical OS version/SDK. Global spoofing causes
    # HAL panic and soft-reboot loops. XSent delivers OS and SDK identity per-process
    # to target apps via XSentModule and libxsent.
    [ -n "$INCREMENTAL" ] && resetprop ro.build.version.incremental "$INCREMENTAL" 2>/dev/null
    resetprop ro.build.version.codename "REL" 2>/dev/null
    resetprop ro.build.version.all_codenames "REL" 2>/dev/null
    resetprop ro.build.version.preview_sdk "0" 2>/dev/null
    resetprop ro.build.version.preview_sdk_fingerprint "0" 2>/dev/null

    sanitize_rom_leaks "$BRAND" "$PRODUCT"
}

# Universal Custom ROM & Residual Identity Leak Sanitizer (all ROMs & devices)
sanitize_rom_leaks() {
    _S_BRAND="$1"
    _S_PRODUCT="$2"
    [ -z "$_S_BRAND" ] && _S_BRAND="$(resetprop persist.sys.xsent.identity.brand 2>/dev/null)"
    [ -z "$_S_PRODUCT" ] && _S_PRODUCT="$(resetprop persist.sys.xsent.identity.product 2>/dev/null)"

    # 1. Align ro.build.flavor (e.g. aosp_tissot-user -> SKR-A0-user)
    if [ -n "$_S_PRODUCT" ]; then
        resetprop ro.build.flavor "${_S_PRODUCT}-user" 2>/dev/null || true
    fi

    # 2. Align ro.com.google.clientidbase* (e.g. android-xiaomi -> android-blackshark)
    if [ -n "$_S_BRAND" ]; then
        _BRAND_LC="$(printf '%s' "$_S_BRAND" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9')"
        if [ -n "$_BRAND_LC" ]; then
            resetprop 2>/dev/null | sed -n 's/^\[\(ro\.com\.google\.clientidbase[^]]*\)\]:.*/\1/p' | while IFS= read -r _cid_key; do
                [ -n "$_cid_key" ] && resetprop "$_cid_key" "android-${_BRAND_LC}" 2>/dev/null || true
            done
        fi
    fi

    # 3. Strip custom ROM camera packages from vendor.camera.aux.packagelist
    _CAM_LIST="$(resetprop vendor.camera.aux.packagelist 2>/dev/null)"
    case "$_CAM_LIST" in
        *lineageos*|*pixelexperience*|*crdroid*|*evolution*|*aospa*)
            _CLEAN_CAM="$(printf '%s' "$_CAM_LIST" | tr ',' '\n' | grep -viE 'lineageos|pixelexperience|crdroid|evolution|aospa' | tr '\n' ',' | sed 's/,$//')"
            [ -n "$_CLEAN_CAM" ] && resetprop vendor.camera.aux.packagelist "$_CLEAN_CAM" 2>/dev/null || true
            ;;
    esac

    # 4. Delete custom ROM branding/device fingerprint props across all popular custom ROMs
    resetprop 2>/dev/null | sed -n 's/^\[\([^]]*\)\]:.*/\1/p' | while IFS= read -r _rom_key; do
        case "$_rom_key" in
            org.pixelexperience.version*|org.pixelexperience.build_*|org.pixelexperience.device|ro.pixelexperience.*|\
            ro.lineage.*|ro.lineageos.*|ro.lineagelegal.*|ro.cm.*|persist.lineage.*|\
            ro.lightning.*|persist.lightning.*|ro.lightningos.*|persist.lightningos.*|\
            ro.mist.*|persist.mist.*|\
            ro.crdroid.*|persist.crdroid.*|\
            ro.evolution.*|ro.evo.*|persist.evolution.*|\
            ro.derp.*|ro.derpfest.*|ro.arrow.*|ro.infinity.*|ro.rising.*|\
            ro.aospa.*|ro.pixelos.*|ro.voltage.*|ro.superior.*|ro.havoc.*|\
            ro.bliss.*|ro.cherish.*|ro.corvus.*|ro.spark.*|ro.xtended.*|\
            ro.aicp.*|ro.omni.*|ro.rr.*|ro.elixir.*|ro.nusantara.*|\
            ro.yaap.*|ro.matrixx.*|ro.afterlife.*|ro.lunaris.*|ro.genesis.*|\
            ro.vendor.qti.va_aosp.*|\
            ro.modversion|ro.custom.build.version|ro.rom.version)
                resetprop --delete "$_rom_key" 2>/dev/null || true
                ;;
        esac
    done
}
