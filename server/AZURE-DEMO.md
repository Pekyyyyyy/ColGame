# Azure 云端 DS 演示部署

## 当前部署：云端直连

2026-11-09 改为 Linux DS 直接运行在原 Azure VM（Standard_B2ats_v2，2 vCPU、1 GiB），不再依赖家中电脑或 frp，无需升级规格。

- 大厅和域名不变：https://gamebrew-peky-74225168233.centralindia.cloudapp.azure.com
- 当前最多 4 个房间，每房间真人与 AI 合计最多 4 席，空房 60 秒后回收。
- 满房后创建请求进入 FIFO 队列，显示排队位置；空位释放后自动创建并连接。支持取消，离线 60 秒未轮询自动清理排队占位。队列最多 32 项，不会挤占已有房间的玩家席位。
- Caddy 将 HTTPS 转给本机 `127.0.0.1:18080` 的 Python 大厅，大厅按需启动 Linux DS。
- 公网 TCP 80/443、UDP 24900–24903；SSH 22 保留来源限制。frps 停用。
- `colgame` 与 `caddy` 开机启动。家庭电脑关机不影响服务。
- 程序：`/opt/colgame/server/`、`/opt/colgame/lobby.py`；配置：`/etc/colgame/lobby.json`。
- 日志：`journalctl -u colgame`、`/var/lib/colgame/rooms/<房间>/server.log`。
- 专用非登录用户运行，服务内存上限 512 MiB。4 间压测已接近 CPU 满载，排队限制超额分配，不保证满载时低延迟。见 [容量测试](../docs/cloud-capacity.md)。

玩家运行完整的 `dist/windows/` 包，使用创建房间、列表和房间码。源码默认大厅已改为公网；单机、局域网和编辑器本地多端调试保留。`COLGAME_LOBBY_URL` 可覆盖大厅地址。

构建：

```powershell
./tools/export-linux-server.ps1
./tools/export-linux-server.ps1 -Probe
./tools/export-windows.ps1
```

Linux 导出依赖锁定的 release 模板和 Rapier x64 库；脚本校验动态库哈希。模板缺失时使用 `./tools/export-windows.ps1 -DownloadTemplates` 下载并验证。保留视觉资源剥离配置。

首次部署将 `dist/linux-server`、`dist/linux-probe`、`server/lobby.py`、`server/cloud` 按仓库结构上传，运行 `sudo sh <目录>/server/cloud/install.sh <目录> 74.225.168.233`。安装只准备文件；更新前停止服务，替换完整导出目录后启动。客户端和 DS 需保持协议版本一致。

正式服务操作：`sudo systemctl restart colgame`。重启会结束房间，应在无玩家时操作。资源查看：`sudo systemctl show colgame -p MemoryCurrent -p MemoryPeak -p CPUUsageNSec`。

公网回归占用正式入口，维护时先 `sudo systemctl stop colgame`，再 `sudo systemctl start colgame-probe`。本机运行 `./tools/test-cloud.ps1 -KeyPath <私钥路径>`，报告在 `build/cloud-test`。无论测试成功与否，结束后执行 `sudo systemctl stop colgame-probe` 和 `sudo systemctl enable --now colgame` 恢复服务。

测试覆盖 4 个 Windows 客户端与 Linux DS 的开局、结算返房、连续两局，并比较地图、结算和最终物理位置，严格检查回滚警告。同机客户端经过公网不等同于多运营商验收。

本次最终严格回归：368 个 RTT 样本，中位数 152.25 ms、P95 191 ms；此前家中转发方案为 286.10 / 317.05 ms。回滚历史不足和差分引用缺失均为 0，最终物理位置误差为 0 px。路线和测试时段不同，结果不是延迟保证。正式导出 DS 的界面测试也通过创建、列表、房间码、重入、无效房间码、缺失凭证和凭证重放校验。

四房间排队版本已与合入后的 zone-2 / winner-1 协议同步导出：`build/capacity/queue-final-4` 记录 4 间、16 客户端连续两局严格通过，最终位置误差小于 1e-12 px，无回滚历史警告。`tests/queue_ui_probe.gd` 对正式云端 DS 验证四房间占满、排队位置、取消重排、释放空位后自动进入；截图为 `build/queue-ui.png`。`python -m unittest discover -s server -p 'test*.py'` 的 10 项测试覆盖四席防超售、FIFO、并发轮询、取消与分配竞争、过期和分配失败恢复。

## 历史记录：家中托管与公网转发（已停用）

以下为迁移前配置，当前不要运行家中 Start-Demo 或 test-public 脚本，也不要恢复转发端口。

部署日期：2026-11-09。Azure 订阅为 Azure for Students，区域为 Central India。

## 入口与服务

- 大厅：`https://gamebrew-peky-74225168233.centralindia.cloudapp.azure.com`
- 健康检查：大厅地址加 `/health`，正常返回 `{"ok":true}`。
- 转发节点：`74.225.168.233`，SSH 用户 `Peky`。
- 资源组：`network-self-group`；VM：`gamebrew`；NSG：`gamebrew-nsg`。
- 云端：Ubuntu 24.04 x64、frps 0.72.0、Caddy。`frps` 和 `caddy` 均由 systemd 管理并开机启动。
- 云端配置：`/etc/frp/frps.toml`、`/etc/caddy/Caddyfile`。隧道密钥不记录在本文。

NSG 保留现有 SSH 来源限制；公网允许 TCP 80/443、UDP 7001 和 UDP 24900–24903。TCP 7000、18080 不对公网开放。

## 家中启动与玩家包

在 PowerShell 7 中运行 `dist/demo-host/Start-Demo.ps1`，保持运行窗口打开。停止时按 Ctrl+C。云端服务自动启动，但家中托管目前需要手动启动；电脑关机、睡眠或断网都会中断服务。

分发完整的 `dist/windows/`，其中 `online.cfg` 已指向公网 HTTPS 大厅。不要分发 `dist/demo-host/` 或私钥。更新源码后需要同时更新客户端和 DS，避免协议版本不一致。

DS 导出必须保留视觉资源剥离配置。修复后 Windows DS 延长测试的峰值工作集约 133 MiB，原先约 2 GiB 的占用来自未剥离的视觉资源。容量评估及复现方式见 [DS 内存排查](../docs/ds-memory.md)。

重新导出及打包：

```powershell
./tools/export-windows.ps1
./tools/export-windows.ps1 -Dedicated
./tools/package-demo.ps1 -PublicHost '74.225.168.233' -LobbyUrl 'https://gamebrew-peky-74225168233.centralindia.cloudapp.azure.com'
```

打包前先停止家中托管；打包后重新运行启动脚本。重复打包保留隧道密钥。

## 公网回归

先停止正常托管，避免占用 8080。以下脚本使用现有 frpc 配置，经 Azure HTTPS 和 UDP 转发测试，运行完回收测试进程。测试后重新启动正常托管。

```powershell
./tools/test-public.ps1 -LobbyUrl 'https://gamebrew-peky-74225168233.centralindia.cloudapp.azure.com' -PublicHost '74.225.168.233'
./tools/test-public.ps1 -LobbyUrl 'https://gamebrew-peky-74225168233.centralindia.cloudapp.azure.com' -PublicHost '74.225.168.233' -UI
```

第一项使用源码探针 DS 和 4 客户端完成两局，比较地图、结算和最终物理状态。第二项使用导出 DS 验证图形界面的创建、房间码、列表、重入和凭证拒绝。

客户端都在同一台本机运行，但数据经过 Azure 公网；这不等于多运营商、不同家庭网络的验收。回滚历史警告的测量、优化和弱网边界见 [公网性能排查](../docs/public-network-performance.md)，仍需实际玩家评估延迟和抖动。

隧道快速重启后，旧代理可能等待心跳超时才释放，短时间出现 `proxy already exists`；等待自动重试，不要同时启动两份托管。

日志：本机 `dist/demo-host/tunnel*.log` 与 `runtime/<房间>/server.log`；云端使用 `journalctl -u frps`、`journalctl -u caddy`。SSH 来源 IP 改变时，需同步调整 Azure 的 SSH 规则。
