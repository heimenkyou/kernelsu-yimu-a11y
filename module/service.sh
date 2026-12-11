#!/system/bin/sh
# 由 KernelSU 在 late_start service 阶段执行，只负责拉起守护进程，不阻塞开机流程。

MODDIR=$(cd "$(dirname "$0")" && pwd)
[ -f "$MODDIR/disable" ] && exit 0
. "$MODDIR/lib.sh"

[ -n "$(daemon_pid)" ] && exit 0

setsid sh "$MODDIR/daemon.sh" < /dev/null > /dev/null 2>&1 &
