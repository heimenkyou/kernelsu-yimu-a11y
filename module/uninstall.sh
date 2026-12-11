#!/system/bin/sh
# 模块卸载时清理常驻进程与运行时目录

MODDIR=$(cd "$(dirname "$0")" && pwd)

pkill -f "$MODDIR/daemon.sh" 2>/dev/null
rm -rf /data/adb/yimu-a11y
