#!/system/bin/sh
# XSent Spoof Framework - Scope Synchronization Engine (IMEI-Ready v2)
# Syncs target.txt AND imei.conf for full spoofing support.

MODDIR="${MODDIR:-$(cd "$(dirname "$0")/.." 2>/dev/null && pwd)}"
CONFIG_DIR="/data/adb/xsent-spoof"
TARGET_FILE="$CONFIG_DIR/target.txt"
IMEI_CONF="$CONFIG_DIR/imei.conf"

# Fallback: copy defaults from installed module if missing
if [ ! -f "$TARGET_FILE" ] && [ -n "$MODDIR" ] && [ -f "$MODDIR/target.txt" ]; then
    mkdir -p "$CONFIG_DIR" 2>/dev/null || true
    cp "$MODDIR/target.txt" "$TARGET_FILE" 2>/dev/null || true
fi
if [ ! -f "$IMEI_CONF" ] && [ -n "$MODDIR" ] && [ -f "$MODDIR/identifiers/imei.conf" ]; then
    mkdir -p "$CONFIG_DIR" 2>/dev/null || true
    cp "$MODDIR/identifiers/imei.conf" "$IMEI_CONF" 2>/dev/null || true
fi

sync_lsposed_scope() {
    # Sync target.txt
    if [ -f "$TARGET_FILE" ]; then
        cp "$TARGET_FILE" /data/local/tmp/xsent_targets.list 2>/dev/null
        chown root:radio /data/local/tmp/xsent_targets.list 2>/dev/null || true
        chmod 0640 /data/local/tmp/xsent_targets.list 2>/dev/null
        chcon u:object_r:system_file:s0 /data/local/tmp/xsent_targets.list 2>/dev/null || true
    fi

    # Sync imei.conf — use /data/adb/xsent-spoof/ (KSU-safe location)
    XSENT_SPOOF_DIR="/data/adb/xsent-spoof"
    mkdir -p "$XSENT_SPOOF_DIR" 2>/dev/null || true
    if [ -f "$IMEI_CONF" ]; then
        cp "$IMEI_CONF" "$XSENT_SPOOF_DIR/xsent_imei.conf" 2>/dev/null
        chown root:root "$XSENT_SPOOF_DIR/xsent_imei.conf" 2>/dev/null || true
        chmod 0600 "$XSENT_SPOOF_DIR/xsent_imei.conf" 2>/dev/null
        chcon u:object_r:system_file:s0 "$XSENT_SPOOF_DIR/xsent_imei.conf" 2>/dev/null || true
    fi

    # Sync to module dir (only if MODDIR already exists)
    if [ -n "$MODDIR" ] && [ -d "$MODDIR" ]; then
        [ -f "$TARGET_FILE" ] && cp "$TARGET_FILE" "$MODDIR/target.txt" 2>/dev/null || true
        if [ -f "$IMEI_CONF" ] && [ -d "$MODDIR/identifiers" ]; then
            cp "$IMEI_CONF" "$MODDIR/identifiers/imei.conf" 2>/dev/null || true
        fi
    fi
}
