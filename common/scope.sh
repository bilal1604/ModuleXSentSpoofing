#!/system/bin/sh
# Common scope publication. Backend adapters must not duplicate this logic.

xsent_publish_scope() {
    _scope="${1:-/data/adb/xsent-spoof/target.txt}"
    [ -r "$_scope" ] || return 0
    cp -f "$_scope" /data/local/tmp/xsent_targets.list 2>/dev/null || true
    cp -f "$_scope" /data/local/tmp/spoof_targets.list 2>/dev/null || true
    chown root:radio /data/local/tmp/xsent_targets.list 2>/dev/null || true
    chmod 0640 /data/local/tmp/xsent_targets.list 2>/dev/null || true
    chcon u:object_r:system_file:s0 /data/local/tmp/xsent_targets.list 2>/dev/null || true
    chown root:radio /data/local/tmp/spoof_targets.list 2>/dev/null || true
    chmod 0640 /data/local/tmp/spoof_targets.list 2>/dev/null || true
    chcon u:object_r:system_file:s0 /data/local/tmp/spoof_targets.list 2>/dev/null || true
}
