# 一木记账无障碍守护

面向 KernelSU 的模块，解决[一木记账](https://www.yimuapp.com/)（包名 `com.wangc.bill`）无障碍服务被系统清理后无法自动恢复的问题。

## 问题

一木记账的自动记账依赖它的无障碍服务：

```
com.wangc.bill/com.google.android.accessibility.selecttospeak.SelectToSpeakService
```

当应用进程被系统清理之后，`AccessibilityManagerService` 中对应的连接记录会变成 `DEAD`，或者服务直接从 `enabled_accessibility_services` 里消失。此后系统不会自行重新绑定，只能在设置里手动关闭再开启无障碍服务，而且每次都要等待确认对话框的倒计时。

## 做法

模块常驻一个守护进程，定时读取 `dumpsys accessibility` 判断绑定状态。发现异常时直接改写 `enabled_accessibility_services`（先移除自己再写回）触发重新绑定。

因为操作的是设置项而不是无障碍设置页面，所以**没有确认对话框，也没有倒计时**。

## 环境要求

- KernelSU 或兼容实现（SukiSU Ultra、APatch 等）
- 已安装一木记账并开启其无障碍服务
- 测试环境：Redmi 23049RAD8C，HyperOS 3.0.5（Android 15）

模块页面（WebUI）依赖 KernelSU 系列的管理器。如果只需要守护功能，Magisk 上也能通过 `service.sh` 运行，只是没有页面。

## 安装

1. 从 [Releases](../../releases) 下载 `yimu_a11y.zip`
2. 在模块管理器中选择从本地安装，选中该压缩包
3. 重启；或立即执行 `su -c 'sh /data/adb/modules/yimu_a11y/ctl.sh start'`

## 控制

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
su -c 'sh /data/adb/modules/yimu_a11y/ctl.sh auto-add on'
su -c 'sh /data/adb/modules/yimu_a11y/ctl.sh auto-add off'
```

### 停用

在模块管理器里停用模块时，模块目录下会生成 `disable` 文件，守护进程会在五秒内自行退出；恢复启用后需要再启动一次，或重启设备。

## 文件位置

| 路径 | 说明 |
| --- | --- |
| `/data/adb/modules/yimu_a11y/` | 模块本体 |
| `/data/adb/yimu-a11y/daemon.log` | 运行日志，保留最近 300 行 |
| `/data/adb/yimu-a11y/daemon.pid` | 守护进程号 |
| `/data/adb/yimu-a11y/auto_add` | 存在时允许把服务重新加回启用列表 |

## 工作方式

守护进程每 5 秒检查一次，超级省电模式状态下每 10 秒一次。判定异常的条件有三个：

1. 服务出现在 `Crashed services` 中
2. 服务在启用列表里，但 `Bound services` 为空
3. 服务完全不在启用列表里（仅在允许自动加回时）

发现异常后执行：

```sh
settings put secure enabled_accessibility_services "<移除自己后的列表>"
sleep 1
settings put secure enabled_accessibility_services "<移除自己后的列表>:<本服务>"
settings put secure accessibility_enabled 1
```

为免与系统反复抢占，十分钟内补救超过 20 次时守护进程会休眠十分钟，并把情况写入日志。

## 已知限制

**超级省电模式内部无法保证。** 该模式会冻结非白名单的后台进程，设备深度休眠时连定时器都停止推进，后台守护进程没有可靠的活动窗口。模块解决的是「被清理之后自动恢复」以及「退出超级省电模式后自动恢复」。

## 许可证

MIT