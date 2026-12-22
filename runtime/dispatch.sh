#!/system/bin/sh
# Single dispatcher. All backend/API branching lives here, never in engines.

MODDIR="${MODDIR:-$(CDPATH= cd -- "${0%/*}/.." 2>/dev/null && pwd)}"
. "$MODDIR/common/runtime_context.sh"

xsent_dispatch_backend() {
    _backend="$(xsent_backend_lane)"
    _api="$(xsent_api_lane)"
    _entry="$MODDIR/backends/${_backend}/${_api}/activate.sh"
    [ -r "$_entry" ] || return 1
    . "$_entry"
    xsent_publish_context
}

xsent_dispatch_mode() {
    _backend="$(xsent_backend_lane)"
    _api="$(xsent_api_lane)"
    _mode="${1:-}"
    case "$_mode" in fast|system) ;; *) return 2 ;; esac
    _entry="$MODDIR/backends/${_backend}/${_api}/${_mode}.sh"
    [ -r "$_entry" ] || return 1
    sh "$_entry"
}
