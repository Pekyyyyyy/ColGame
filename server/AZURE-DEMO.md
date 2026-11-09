# Azure 演示部署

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
