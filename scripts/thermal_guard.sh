#!/system/bin/sh
# XSent Universal Thermal & Memory Stability Guard
# Works across Qualcomm Snapdragon, MediaTek, Exynos, Tensor, and Unisoc devices.
# - Auto-discovers all cpufreq policies and valid frequency tables (zero hardcoded clocks)
# - Repairs broken schedutil 0us rate limits only when misconfigured
# - Scales VM memory tuning by total device RAM to prevent kswapd0 thrashing & black freezes
# - Provides adaptive thermal throttling with hysteresis (especially when Android Thermal HAL is missing)
# Opt-out: setprop persist.sys.xsent.thermal_guard off

PID_FILE="/dev/xsent_thermal_guard.pid"
LOG_FILE="/dev/xsent_thermal_guard.log"

case "$(getprop persist.sys.xsent.thermal_guard 2>/dev/null | tr '[:upper:]' '[:lower:]')" in
    off|0|false|no) exit 0 ;;
esac

# Stop any previous instance cleanly
if [ -f "$PID_FILE" ]; then
    OLD_PID="$(cat "$PID_FILE" 2>/dev/null)"
    if [ -n "$OLD_PID" ] && [ -d "/proc/$OLD_PID" ]; then
        kill "$OLD_PID" 2>/dev/null || true
        sleep 1
    fi
fi

# 1. Repair broken schedutil rate limits (only if currently 0)
for sdir in /sys/devices/system/cpu/cpufreq/policy*/schedutil /sys/devices/system/cpu/cpufreq/schedutil; do
    [ -d "$sdir" ] || continue
    if [ -w "$sdir/up_rate_limit_us" ]; then
        cur_up="$(cat "$sdir/up_rate_limit_us" 2>/dev/null)"
        [ "$cur_up" = "0" ] && echo 4000 > "$sdir/up_rate_limit_us" 2>/dev/null || true
    fi
    if [ -w "$sdir/down_rate_limit_us" ]; then
        cur_dn="$(cat "$sdir/down_rate_limit_us" 2>/dev/null)"
        [ "$cur_dn" = "0" ] && echo 20000 > "$sdir/down_rate_limit_us" 2>/dev/null || true
    fi
done

# 2. RAM-aware VM memory tuning (prevents kswapd0 burn & eMMC stall ANRs)
MEM_TOTAL_KB="$(awk '/^MemTotal:/ { print $2; exit }' /proc/meminfo 2>/dev/null)"
case "$MEM_TOTAL_KB" in ''|*[!0-9]*) MEM_TOTAL_KB=4194304 ;; esac

cur_swap="$(cat /proc/sys/vm/swappiness 2>/dev/null)"
case "$cur_swap" in ''|*[!0-9]*) cur_swap=60 ;; esac

if [ "$MEM_TOTAL_KB" -le 4500000 ]; then
    # Low-RAM devices (<= 4GB)
    [ "$cur_swap" -gt 60 ] && echo 60 > /proc/sys/vm/swappiness 2>/dev/null || true
    cur_dr="$(cat /proc/sys/vm/dirty_ratio 2>/dev/null)"
    case "$cur_dr" in ''|*[!0-9]*) cur_dr=15 ;; esac
    [ "$cur_dr" -gt 15 ] && echo 15 > /proc/sys/vm/dirty_ratio 2>/dev/null || true

    cur_dbr="$(cat /proc/sys/vm/dirty_background_ratio 2>/dev/null)"
    case "$cur_dbr" in ''|*[!0-9]*) cur_dbr=5 ;; esac
    [ "$cur_dbr" -gt 5 ] && echo 5 > /proc/sys/vm/dirty_background_ratio 2>/dev/null || true

    cur_mfk="$(cat /proc/sys/vm/min_free_kbytes 2>/dev/null)"
    case "$cur_mfk" in ''|*[!0-9]*) cur_mfk=16384 ;; esac
    [ "$cur_mfk" -lt 16384 ] && echo 16384 > /proc/sys/vm/min_free_kbytes 2>/dev/null || true
else
    # Mid/High-RAM devices (> 4GB): only cap extreme swappiness
    [ "$cur_swap" -ge 90 ] && echo 60 > /proc/sys/vm/swappiness 2>/dev/null || true
fi

# 3. Clean bloated /data/anr only if > 30MB
if [ -d /data/anr ]; then
    ANR_KB="$(du -sk /data/anr 2>/dev/null | awk '{ print $1 }')"
    case "$ANR_KB" in
        ''|*[!0-9]*) ;;
        *) [ "$ANR_KB" -gt 30720 ] && rm -f /data/anr/anr_* 2>/dev/null || true ;;
    esac
fi

# 4. Discover CPU policies dynamically
POLICIES=""
for p in /sys/devices/system/cpu/cpufreq/policy*; do
    [ -r "$p/cpuinfo_max_freq" ] && [ -w "$p/scaling_max_freq" ] && POLICIES="$POLICIES $p"
done
if [ -z "$POLICIES" ]; then
    for p in /sys/devices/system/cpu/cpu0/cpufreq; do
        [ -r "$p/cpuinfo_max_freq" ] && [ -w "$p/scaling_max_freq" ] && POLICIES="$p"
    done
fi
[ -n "$POLICIES" ] || exit 0

# Detect whether Android Thermal HAL is healthy
BASE_PCT=100
if command -v dumpsys >/dev/null 2>&1; then
    if dumpsys thermalservice 2>/dev/null | grep -q "HAL Ready: false"; then
        BASE_PCT=90
    fi
fi

# Normalize raw thermal zone temperature to millidegrees Celsius
norm_mc() {
    v="$1"
    case "$v" in ''|*[!0-9-]*) echo 0; return ;; esac
    [ "$v" -le 0 ] && { echo 0; return; }
    if [ "$v" -ge 1000 ]; then
        echo "$v"
    elif [ "$v" -ge 150 ]; then
        echo $((v * 100))
    else
        echo $((v * 1000))
    fi
}

# Discover real battery & CPU thermal zones across SoCs
BAT_ZONE=""
CPU_ZONE=""
for z in /sys/class/thermal/thermal_zone*; do
    [ -r "$z/type" ] && [ -r "$z/temp" ] || continue
    t="$(cat "$z/type" 2>/dev/null | tr '[:upper:]' '[:lower:]')"
    v="$(norm_mc "$(cat "$z/temp" 2>/dev/null)")"

    if [ -z "$BAT_ZONE" ]; then
        case "$t" in
            battery|bms|sec-battery|mtktsbattery|battery_temp|batt_therm)
                if [ "$v" -ge 10000 ] && [ "$v" -le 75000 ]; then
                    BAT_ZONE="$z/temp"
                fi
                ;;
        esac
    fi

    if [ -z "$CPU_ZONE" ]; then
        case "$t" in
            cpu-0-0-usr|cpu-1-0-usr|cpu0-gold-usr|cpu0-silver-usr|apc1-l2-usr|apc1-cpu0-usr|cpu_thermal|soc_thermal|mtktscpu|big|mid|little|cluster0|cluster1|tsens_tz_sensor*)
                if [ "$v" -ge 15000 ] && [ "$v" -le 115000 ]; then
                    CPU_ZONE="$z/temp"
                fi
                ;;
        esac
    fi
done

# Pick highest valid frequency <= (cpuinfo_max_freq * pct / 100) for a policy
apply_policy_pct() {
    pdir="$1"
    pct="$2"
    maxf="$(cat "$pdir/cpuinfo_max_freq" 2>/dev/null)"
    case "$maxf" in ''|*[!0-9]*) return ;; esac
    target=$((maxf * pct / 100))
    chosen=""

    if [ -r "$pdir/scaling_available_frequencies" ]; then
        min_seen=""
        for f in $(cat "$pdir/scaling_available_frequencies" 2>/dev/null); do
            case "$f" in ''|*[!0-9]*) continue ;; esac
            if [ -z "$min_seen" ] || [ "$f" -lt "$min_seen" ]; then
                min_seen="$f"
            fi
            if [ "$f" -le "$target" ]; then
                if [ -z "$chosen" ] || [ "$f" -gt "$chosen" ]; then
                    chosen="$f"
                fi
            fi
        done
        [ -z "$chosen" ] && chosen="$min_seen"
    else
        chosen="$target"
    fi

    [ -n "$chosen" ] && echo "$chosen" > "$pdir/scaling_max_freq" 2>/dev/null || true
}

apply_all_pct() {
    pct="$1"
    for p in $POLICIES; do
        apply_policy_pct "$p" "$pct"
    done
}

# Apply baseline cap immediately
apply_all_pct "$BASE_PCT"

# If no thermal sensors were readable, one-shot tuning is still applied; exit cleanly
[ -n "$BAT_ZONE" ] || [ -n "$CPU_ZONE" ] || exit 0

# Launch ultra-lightweight adaptive thermal loop (10s poll, <0.01% CPU)
(
    CUR_PCT="$BASE_PCT"
    echo "$(date '+%Y-%m-%d %H:%M:%S') started (ram=${MEM_TOTAL_KB}kB base=${BASE_PCT}% bat=${BAT_ZONE:-none} cpu=${CPU_ZONE:-none})" > "$LOG_FILE"

    while true; do
        BAT=30000
        CPU=40000
        [ -r "$BAT_ZONE" ] && BAT="$(norm_mc "$(cat "$BAT_ZONE" 2>/dev/null)")"
        [ -r "$CPU_ZONE" ] && CPU="$(norm_mc "$(cat "$CPU_ZONE" 2>/dev/null)")"
        [ "$BAT" -le 0 ] && BAT=30000
        [ "$CPU" -le 0 ] && CPU=40000

        TARGET="$CUR_PCT"

        # Step down immediately on high temperature
        if [ "$BAT" -ge 45000 ] || [ "$CPU" -ge 80000 ]; then
            TARGET=55
        elif [ "$BAT" -ge 42000 ] || [ "$CPU" -ge 72000 ]; then
            [ "$CUR_PCT" -gt 70 ] && TARGET=70
        elif [ "$BAT" -ge 39000 ] || [ "$CPU" -ge 62000 ]; then
            [ "$CUR_PCT" -gt 85 ] && TARGET=85
        fi

        # Step back up with hysteresis (only after cooling down cleanly)
        if [ "$CUR_PCT" -eq 55 ] && [ "$BAT" -le 42000 ] && [ "$CPU" -le 72000 ]; then
            TARGET=70
        elif [ "$CUR_PCT" -eq 70 ] && [ "$BAT" -le 39000 ] && [ "$CPU" -le 64000 ]; then
            TARGET=85
        elif [ "$CUR_PCT" -eq 85 ] && [ "$BAT" -le 36500 ] && [ "$CPU" -le 55000 ]; then
            TARGET="$BASE_PCT"
        fi

        if [ "$TARGET" -ne "$CUR_PCT" ]; then
            CUR_PCT="$TARGET"
            apply_all_pct "$CUR_PCT"
            echo "$(date '+%Y-%m-%d %H:%M:%S') cap->${CUR_PCT}% (bat=$BAT cpu=$CPU)" >> "$LOG_FILE"
        fi

        sleep 10
    done
) </dev/null >/dev/null 2>&1 &
echo "$!" > "$PID_FILE"
exit 0
