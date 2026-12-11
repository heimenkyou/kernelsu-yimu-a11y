#!/system/bin/sh
# 一木记账无障碍守护进程本体
#
# 背景：系统清掉一木记账的后台进程之后，AccessibilityManagerService 中对应的连接记录
#       会变成 DEAD，或者服务直接从启用列表里消失。此后系统不会自行重新绑定，
#       只能在设置里手动关闭再开启无障碍服务，还要等待确认对话框的倒计时。
# 做法：定时检查无障碍服务的绑定状态，发现异常就改写 enabled_accessibility_services
#       触发重新绑定。该操作直接写设置项，不经过无障碍设置页面，因此没有确认对话框，
#       也没有倒计时等待。

MODDIR=$(cd "$(dirname "$0")" && pwd)
. "$MODDIR/lib.sh"

TICK_IDLE=5      # 普通状态下的检查间隔（秒）
TICK_SSM=10      # 超级省电模式状态下的检查间隔（秒）
BURST_LIMIT=20   # 10 分钟内最多补救次数，超过后休眠，避免与系统反复抢占
BURST_WINDOW=600
BACKOFF_MAX=8    # 连续失败达到该次数后降频到 60 秒

echo $$ > "$PIDFILE"
trap 'rm -f "$PIDFILE"' EXIT
log BOOT "守护进程启动，进程号 $$"

# 等待系统启动完成，否则 dumpsys 和 settings 可能取不到数据
i=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ "$i" -lt 150 ]; do
    sleep 2
    i=$((i + 1))
done

prev_ssm=""
fail_streak=0
burst_start=$(date +%s)
burst_count=0

# 记录一次补救动作，超过突发上限则休眠
note_fix() {
    now=$(date +%s)
    if [ $((now - burst_start)) -gt "$BURST_WINDOW" ]; then
        burst_start=$now
        burst_count=0
    fi
    burst_count=$((burst_count + 1))
    if [ "$burst_count" -gt "$BURST_LIMIT" ]; then
        log ERROR "10 分钟内补救超过 $BURST_LIMIT 次，判定系统在强制清理，休眠 10 分钟"
        sleep "$BURST_WINDOW"
        burst_start=$(date +%s)
        burst_count=0
        return 1
    fi
    return 0
}

while :; do
    if module_disabled; then
        log INFO "模块已被停用，守护进程退出"
        exit 0
    fi

    ssm=$(settings get system power_supersave_mode_open 2>/dev/null)
    case "$ssm" in 1) ;; *) ssm=0 ;; esac

    if [ "$ssm" != "$prev_ssm" ]; then
        log INFO "超级省电模式状态: [$prev_ssm] -> [$ssm]"
        if [ "$prev_ssm" = "1" ]; then
            fail_streak=0
            sleep 3   # 退出超级省电模式时系统仍在恢复，先等它稳定
            if r=$(need_fix); then
                log WARN "退出超级省电模式后发现异常($r)，立即补救"
                note_fix && rebind
            else
                log INFO "退出超级省电模式，状态正常"
            fi
        fi
        prev_ssm="$ssm"
    fi

    if r=$(need_fix); then
        fail_streak=$((fail_streak + 1))
        log WARN "检测到异常($r)，第 $fail_streak 次补救"
        if note_fix; then
            rebind && fail_streak=0
        fi
        if [ "$fail_streak" -ge "$BACKOFF_MAX" ]; then
            log ERROR "连续 $fail_streak 次失败，降频到 60 秒"
            sleep 60
            continue
        fi
    else
        fail_streak=0
    fi

    if [ "$ssm" = "1" ]; then
        sleep "$TICK_SSM"
    else
        sleep "$TICK_IDLE"
    fi
done
