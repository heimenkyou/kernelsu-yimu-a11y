# 公共定义与函数，由 daemon.sh、ctl.sh、service.sh 共同引用。
# 本文件只定义内容，不执行动作，避免被引用时产生副作用。

SVC="com.wangc.bill/com.google.android.accessibility.selecttospeak.SelectToSpeakService"
PKG="com.wangc.bill"

RUNDIR="/data/adb/yimu-a11y"
LOG="$RUNDIR/daemon.log"
PIDFILE="$RUNDIR/daemon.pid"
FLAG_AUTO_ADD="$RUNDIR/auto_add"

mkdir -p "$RUNDIR"

log() {
    printf '%s [%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1" "$2" >> "$LOG"
    n=$(wc -l < "$LOG" 2>/dev/null)
    if [ "${n:-0}" -gt 500 ]; then
        tail -n 300 "$LOG" > "$LOG.new" && mv "$LOG.new" "$LOG"
    fi
}

# 模块是否被管理器停用（管理器在模块目录下创建 disable 文件）
module_disabled() {
    [ -f "$MODDIR/disable" ]
}

# 守护进程是否在运行，返回进程号，未运行则返回空
daemon_pid() {
    p=$(cat "$PIDFILE" 2>/dev/null)
    case "$p" in
        ''|*[!0-9]*) echo ""; return ;;
    esac
    [ -d "/proc/$p" ] || { echo ""; return; }
    grep -q "daemon.sh" "/proc/$p/cmdline" 2>/dev/null || { echo ""; return; }
    echo "$p"
}

# 只提取 user 0 那一段无障碍状态，避免与 user 999 的空段混淆
a11y_block() {
    dumpsys accessibility 2>/dev/null | awk '
        index($0, "attributes:") > 0 { f = (index($0, "id=0,") > 0) }
        f
        index($0, "Crashed services:") > 0 { exit }
    '
}

enabled_list() {
    v=$(settings get secure enabled_accessibility_services 2>/dev/null)
    case "$v" in null) v="" ;; esac
    printf '%s' "$v"
}

# 判断是否需要补救：输出原因并返回 0 表示需要，返回 1 表示正常
need_fix() {
    blk=$(a11y_block)
    case "$blk" in
        *"Crashed services:{{$PKG/"*) echo crashed; return 0 ;;
    esac
    case "$blk" in
        *"Enabled services:{"*"$PKG/"*)
            case "$blk" in
                *"Bound services:{}"*) echo unbound; return 0 ;;
            esac
            return 1
            ;;
    esac
    if [ -e "$FLAG_AUTO_ADD" ]; then echo missing; return 0; fi
    return 1
}

# 先把自己从启用列表里摘掉再放回，设置项发生变化，系统才会重新绑定
rebind() {
    cur=$(enabled_list)
    rest=$(printf '%s\n' "$cur" | tr ':' '\n' | grep -vF "$SVC" | awk 'NF{printf "%s%s", (n++ ? ":" : ""), $0}')
    log INFO "重新绑定: 原列表=[$cur] 移除自身后=[$rest]"
    settings put secure enabled_accessibility_services "$rest"
    sleep 1
    if [ -n "$rest" ]; then
        settings put secure enabled_accessibility_services "$rest:$SVC"
    else
        settings put secure enabled_accessibility_services "$SVC"
    fi
    settings put secure accessibility_enabled 1
    sleep 1
    r=$(need_fix)
    if [ -z "$r" ]; then
        log INFO "重新绑定成功"
        return 0
    fi
    log WARN "重新绑定后仍然异常($r)"
    return 1
}
