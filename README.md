# 一木记账无障碍守护

KernelSU 模块。在系统清掉一木记账的进程之后，自动把它的无障碍服务重新绑定，无需再手动关闭再开启。

## 问题

如果使用小米或红米手机（同类强力后台清理与省电机制的机型也可能出现类似情况），又依赖一木记账自动记账，下面这个场景大概率不陌生：

1. 电量低，打开超级省电模式。
2. 超级省电把一木记账的后台清掉，它的无障碍服务随之失效。
3. 退出超级省电之后，服务**不会自己恢复**。设置里它仍然显示为已开启，实际已经不在工作——一种「开着但是坏了」的假死状态，自动记账不再有任何反应。
4. 想恢复只能去无障碍设置里把「一木记账」关掉再打开，中间还要等一个确认提示，实际等待时间通常在十秒左右（不同机型与系统负载下可能略有差异）。

同样的事情也会发生在应用被系统清理、强制停止、内存回收之后。超级省电只是最容易碰上的一种触发方式。

原因在于：应用进程被清掉时，系统的无障碍管理器会把对应服务标记为已崩溃或直接从启用列表移除，之后不会自行重试。只有设置项发生变化，它才会重新建立绑定。

## 这个模块做什么

模块常驻一个守护进程，定时检查无障碍服务的真实状态。发现它已经失效，就直接改写系统设置触发重新绑定。因为改的是设置项而不是无障碍设置页面，所以**没有确认弹窗，也没有倒计时**。

处理三种情况：

| 状态 | 处理 |
| --- | --- |
| 服务被列入 `Crashed services` | 重新绑定 |
| 服务在启用列表里，但没有任何绑定 | 重新绑定 |
| 服务从启用列表里消失（例如被强制停止） | 写回启用列表，可关闭此行为 |

开销可以忽略：实测守护进程每小时消耗 1 到 3 CPU 秒；设备休眠时进程停摆，不产生任何开销。

## 这个模块不做什么

- **不保证超级省电模式运行期间一直可用。** 该模式会冻结非白名单的后台进程，设备深度休眠时连定时器都停止推进，任何后台守护在其中都没有可靠的活动窗口。模块解决的是「失效之后自动恢复」，包括退出超级省电之后。
- 不修改一木记账本身，不接管它的记账功能。
- 不适用于其他应用。服务组件名是写死的，只对应一木记账。

## 适用条件

- 手机已 root，使用 KernelSU、SukiSU Ultra 或 APatch
- 已安装一木记账（`com.wangc.bill`），并已开启它的无障碍服务
- 测试环境：Redmi 23049RAD8C，HyperOS 3.0.5（Android 15）

模块页面依赖 KernelSU 系列的管理器。如果只需要后台守护功能，Magisk 上也能通过 `service.sh` 运行，只是没有页面。

## 安装

1. 从 [Releases](../../releases) 下载 `yimu_a11y.zip`
2. 在模块管理器中选择从本地安装，选中该压缩包
3. 重启设备

无需重启的话，安装后立即执行一次也能生效：

```sh
su -c 'sh /data/adb/modules/yimu_a11y/ctl.sh start'
```

### 确认在工作

```sh
su -c 'sh /data/adb/modules/yimu_a11y/ctl.sh status'
```

```text
DAEMON_RUNNING=1
DAEMON_PID=16102
MODULE_DISABLED=0
AUTO_ADD=1
A11Y=ok
```

- `DAEMON_RUNNING=1`：守护进程正在运行（`DAEMON_PID` 为对应进程号）
- `MODULE_DISABLED=0`：模块未处于停用状态
- `AUTO_ADD=1`：允许在服务从启用列表消失时自动写回（关闭后为 `0`）
- `A11Y=ok`：无障碍服务当前处于正常绑定状态；若显示 `crashed`、`unbound` 或 `missing`，说明检测到异常但尚未恢复，可执行 `ctl.sh fix` 手动触发一次处理

## 使用

### 模块页面

模块列表中出现「一木记账无障碍守护」后，点击条目上的按钮进入。页面提供：

- 守护进程状态与进程号，启动 / 重启 / 停止
- 无障碍服务绑定状态与异常原因，立即修复
- 服务不在启用列表时是否自动加回
- 最近 120 行运行日志

### 命令行

```sh
su -c 'sh /data/adb/modules/yimu_a11y/ctl.sh status'
su -c 'sh /data/adb/modules/yimu_a11y/ctl.sh start'
su -c 'sh /data/adb/modules/yimu_a11y/ctl.sh stop'
su -c 'sh /data/adb/modules/yimu_a11y/ctl.sh restart'
su -c 'sh /data/adb/modules/yimu_a11y/ctl.sh fix'
su -c 'sh /data/adb/modules/yimu_a11y/ctl.sh log 100'
su -c 'sh /data/adb/modules/yimu_a11y/ctl.sh auto-add off'
```

关闭自动加回之后，只有「服务仍在启用列表但未绑定」这种情况会被修复；服务被强制停止、从列表消失时不再自动写回。

### 停用与卸载

在模块管理器里停用模块时，模块目录下会生成 `disable` 文件，守护进程会在五秒内自行退出。重新启用后需要再启动一次，或重启设备。

卸载模块时 `uninstall.sh` 会结束守护进程并删除 `/data/adb/yimu-a11y`。卸载后如果服务处于假死状态，仍需手动关闭再开启一次无障碍服务。

## 工作原理

无障碍服务的启用状态保存在设置项 `enabled_accessibility_services` 中，格式是以冒号分隔的组件名列表（本模块对应组件为 `com.wangc.bill/com.google.android.accessibility.selecttospeak.SelectToSpeakService`）。

应用进程被清掉之后，无障碍管理器内部对应的连接记录变成 `DEAD`，服务被加入 `Crashed services`，但设置项不变，管理器也不会重试。因此手动关闭再开启之所以有效，是因为它改动了这个设置项。

守护进程做的也是同一件事，只是直接写：

```sh
# 先把自己从列表里摘掉
settings put secure enabled_accessibility_services "<其他服务>"
# 再放回去，触发重新绑定
settings put secure enabled_accessibility_services "<其他服务>:<本服务>"
settings put secure accessibility_enabled 1
```

判定依据来自 `dumpsys accessibility` 中 user 0 那一段的三行：`Bound services`、`Enabled services`、`Crashed services`。只读取这一段，避免与 user 999 的空段混淆。

轮询间隔：普通状态五秒，超级省电模式十秒。为免与系统反复抢占，十分钟内补救超过 20 次时守护进程会休眠十分钟，并把情况写入日志。

## 文件位置

| 路径 | 说明 |
| --- | --- |
| `/data/adb/modules/yimu_a11y/` | 模块本体 |
| `/data/adb/yimu-a11y/daemon.log` | 运行日志，保留最近 300 行 |
| `/data/adb/yimu-a11y/daemon.pid` | 守护进程号 |
| `/data/adb/yimu-a11y/auto_add` | 存在时允许把服务重新加回启用列表 |

## 许可证

[MIT](LICENSE)
