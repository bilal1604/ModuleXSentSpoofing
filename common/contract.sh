#!/system/bin/sh
# Runtime contract shared by every backend/API entrypoint.

xsent_set_contract() {
    XSENT_RUNTIME_BACKEND="$1"
    XSENT_API_LANE="$2"
    XSENT_RUNTIME_MODE="$3"

    case "$XSENT_RUNTIME_BACKEND" in xsent|xposed) ;; *) return 2 ;; esac
    case "$XSENT_API_LANE" in legacy|modern) ;; *) return 2 ;; esac
    case "$XSENT_RUNTIME_MODE" in fast|system) ;; *) return 2 ;; esac

    export XSENT_RUNTIME_BACKEND XSENT_API_LANE XSENT_RUNTIME_MODE
    # apply_runtime.sh publishes these with the validated snapshot.
}
