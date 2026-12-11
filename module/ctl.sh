#!/system/bin/sh
# 命令行控制入口，供模块页面和 Termux 调用。
# 模块页面通过 KernelSU 注入的 ksu.exec 以 root 身份执行本脚本。

MODDIR=$(cd "$(dirname "$0")" && pwd)
. "$MODDIR/lib.sh"

start_daemon() {
    setsid sh "$MODDIR/daemon.sh" < /dev/null > /dev/null 2>&1 &
    sleep 2
    [ -n "$(daemon_pid)" ]
}

stop_daemon() {
    p=$(daemon_pid)
    [ -n "$p" ] && kill "$p" 2>/dev/null
    sleep 1
    [ -z "$(daemon_pid)" ]
}

case "$1" in
status)
    p=$(daemon_pid)
    if [ -n "$p" ]; then
        echo "DAEMON_RUNNING=1"
        echo "DAEMON_PID=$p"
    else
        echo "DAEMON_RUNNING=0"
        echo "DAEMON_PID=0"
    fi
    if module_disabled; then echo "MODULE_DISABLED=1"; else echo "MODULE_DISABLED=0"; fi
    if [ -f "$FLAG_AUTO_ADD" ]; then echo "AUTO_ADD=1"; else echo "AUTO_ADD=0"; fi
    r=$(need_fix)
    if [ -n "$r" ]; then echo "A11Y=$r"; else echo "A11Y=ok"; fi
    ;;

start)
    if [ -n "$(daemon_pid)" ]; then echo "ALREADY_RUNNING"; exit 0; fi
    if module_disabled; then echo "MODULE_DISABLED"; exit 1; fi
    if start_daemon; then echo "STARTED"; else echo "FAILED"; exit 1; fi
    ;;

stop)
    if [ -z "$(daemon_pid)" ]; then echo "NOT_RUNNING"; exit 0; fi
    if stop_daemon; then echo "STOPPED"; else echo "FAILED"; exit 1; fi
    ;;

restart)
    stop_daemon
    if module_disabled; then echo "MODULE_DISABLED"; exit 1; fi
    if start_daemon; then echo "RESTARTED"; else echo "FAILED"; exit 1; fi
    ;;

fix)
    if r=$(need_fix); then
        if rebind; then echo "FIXED $r"; else echo "FAILED $r"; exit 1; fi
    else
        echo "OK"
    fi
    ;;

log)
    tail -n "${2:-80}" "$LOG" 2>/dev/null
    ;;

enable)
    rm -f "$MODDIR/disable"
    echo "ENABLED"
    ;;

disable)
    touch "$MODDIR/disable"
    stop_daemon
    echo "DISABLED"
    ;;

auto-add)
    case "$2" in
        1|on) touch "$FLAG_AUTO_ADD"; echo "AUTO_ADD=1" ;;
        *) rm -f "$FLAG_AUTO_ADD"; echo "AUTO_ADD=0" ;;
    esac
    ;;

*)
    echo "用法: ctl.sh status|start|stop|restart|fix|log [行数]|enable|disable|auto-add on|off"
    ;;
esac
