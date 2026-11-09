# 演示联机托管

当前 Azure 演示使用云端 Linux DS 直连，见 [Azure 云端 DS 部署](AZURE-DEMO.md)。下文家中 Windows + frp 为保留的历史方案，不是当前线上架构。

玩家使用「创建房间」「加入房间」、房间列表和 6 位房间码联机，不需要填写 IP 或安装 VPN。单机、本地开房和地址连接继续保留。

当前交付支持家中 Windows 运行大厅和 Godot DS，公网小型服务器运行 frps 和 Caddy。家中 frpc 主动连接公网服务器，因此不要求家宽有公网 IPv4。经 Azure 公网转发的同机四客户端短时测试已有记录，见 [公网测试记录](../docs/public-network-performance.md)；该测试不能代替跨运营商验收或长期容量测试。

## 分工和容量

| 位置 | 程序 | 职责 |
| --- | --- | --- |
| 家中 Windows | `lobby.py`、`ColGameServer.exe`、frpc | 创建与查询房间，启动和回收 DS，运行对局 |
| 公网服务器 | frps、Caddy | 转发 UDP 对局流量，提供 HTTPS 大厅入口 |
| 玩家电脑 | `ColGame.exe` 和随包配置 | 自动连接大厅及指定 DS |

默认最多 4 个房间，每房间真人与 AI 合计最多 4 席。每个房间独占一个 DS 进程和 UDP 端口。这个数量是配置上限，不是已经压测证明的机器容量。先用一个房间进行异地测试，再逐步增加并观察家中 CPU、上传带宽及延迟。

## 先在本机验证

开发环境需要 Godot 4.7.2、现有 Windows 导出模板、Python 3.10 或更新版本及 PowerShell 7。

在项目根目录运行：

```powershell
./tools/export-windows.ps1
./tools/export-windows.ps1 -Dedicated
./tools/package-demo.ps1
```

启动 `dist/demo-host/Start-Demo.ps1`，保持窗口打开，再运行 `dist/windows/ColGame.exe`。创建房间后复制房间码，在另一个客户端中加入。默认配置只连接 `127.0.0.1`，不能把这个本机测试包直接发给异地玩家。

托管包只需要 Python 和 PowerShell，不需要 Godot 编辑器。停止托管时使用 Ctrl+C；大厅会结束自己启动的 DS。强行结束任务或电脑断电不提供对局恢复。

## 配置公网转发

准备一台带公网 IPv4、允许 UDP 入站的小型服务器，以及一个可指向该 IP 的域名。可以从 1 vCPU、1 GB 内存的转发节点开始验证；最终配置和带宽按实际流量调整。节点位置应兼顾家中电脑和测试玩家的网络延迟。

1. 将域名的 A 记录指向公网服务器。示例使用 `play.example.com`，实际部署时替换。
2. 在项目根目录生成公网配置：

   ```powershell
   ./tools/package-demo.ps1 -PublicHost '公网IPv4或主机名' -LobbyUrl 'https://play.example.com'
   ```

3. 从 [frp 官方发行页](https://github.com/fatedier/frp/releases) 下载**同一版本**的 Windows x64 frpc 和公网服务器系统对应的 frps，校验发行页提供的校验值。将 `frpc.exe` 放入 `dist/demo-host/`。不要将隧道密钥或整个托管包发送给玩家。
4. 在公网服务器安装 frps，将 `dist/demo-host/relay/frps.toml` 放到 frps 工作目录。使用 `frps -c frps.toml` 启动。使用 `frps verify -c frps.toml` 和家中 `frpc.exe verify -c frpc.toml` 检查所用版本是否接受生成配置。
5. 在公网服务器安装 [Caddy](https://caddyserver.com/docs/install)，使用生成的 `relay/Caddyfile`。域名可解析到服务器且 80/443 可达后，由 Caddy 提供有效 HTTPS 证书，再代理至本机 `127.0.0.1:18080`。可用 `caddy validate --config Caddyfile --adapter caddyfile` 检查配置，再用 `caddy run --config Caddyfile --adapter caddyfile` 前台验证。
6. 在云安全组和公网服务器防火墙放行下表端口。frps 与 Caddy 的持久服务安装方式以所选操作系统为准。
7. 在家中运行 `Start-Demo.ps1`。它启动 frpc 和大厅，大厅按需启动 DS。家中电脑需保持开机、联网，防火墙允许这些程序本地通信和主动出站。
8. 从另一条网络访问 `https://play.example.com/health`，应返回 `{"ok":true}`。随后让两名异地玩家使用同一份客户端完成创建、加入、开局和返房。

| 公网入站端口 | 用途 |
| --- | --- |
| TCP 80、443 | Caddy 证书申请及 HTTPS 大厅 |
| UDP 7001 | 家中 frpc 到 frps 的 QUIC 隧道 |
| UDP 24900–24903 | 4 个 DS 房间的玩家入口 |

frps 配置中的 TCP 7000 是控制监听端口；当前家中配置使用 QUIC 7001，不需要对外放行 TCP 7000。TCP 18080 仅供公网机器上的 Caddy 访问，不应对公网放行。管理用 SSH 端口按自己的运维配置单独限制。

生成的 `frpc.toml` 和 `frps.toml` 使用相同的随机隧道密钥，重复打包会保留原密钥。frp 的 UDP/TCP 代理与 QUIC 传输是两层配置：玩家到公网入口仍然是 ENet UDP，家中到转发节点走 QUIC。若所在网络不允许 QUIC，需要调整隧道方案并重新进行延迟和丢包验证。

参考：[frp TCP/UDP 代理](https://gofrp.org/en/docs/features/tcp-udp/)、[客户端传输配置](https://gofrp.org/en/docs/reference/client-configures/)、[服务端配置](https://gofrp.org/en/docs/reference/server-configures/)。

## 发给玩家

只分发完整的 `dist/windows/`。打包脚本会在该目录写入 `online.cfg`，内含部署者设置的 HTTPS 大厅地址。玩家解压后直接运行游戏，选择「创建房间」或「加入房间」。首次创建时可能等待几秒，随后在备战大厅复制房间码。

不要只复制 EXE；PCK、Rapier DLL、许可证和 `online.cfg` 需要一起分发。更换公网入口后重新打包分发配置。家宽 IP 变化不要求更新客户端，前提是家中隧道能重新连接固定的公网节点。

## 生命周期与已知限制

- 创建成功后分配 DS，30 秒有效的一次性入场凭证占用一个席位。服务器校验名字、版本、凭证和人数；重复凭证、过期凭证与无凭证的直接加入会被拒绝。
- 结算返房保留房间码。管理员离开后按现有逻辑转交；对局中玩家掉线仍取消本局，暂不支持重连或中途加入。
- 空房且没有有效待入场凭证时，默认 60 秒后回收 DS，房间码随之失效。
- 大厅每秒检查 DS。进程退出或状态心跳失联会撤下房间。后台重启会丢失房间列表，演示版不提供持久化账号、好友关系或跨重启恢复。
- 房间列表是公开的，房间码用于定位房间，不是私密房间密码。当前用于受控演示；不包含完整公开运营的身份和防滥用体系。
- 多个客户端同时断开时，已有 Godot ENet 退出转发日志问题仍可能出现；房间可以复位，但不能宣称同时退出已做到无错误日志。
- frp 与公网节点增加一段网络路径。家中上传带宽、睡眠、断网都会影响所有玩家。Linux 只用于转发节点，不需要 Linux 版游戏 DS。

## 日志与检查

`demo-host/runtime/<随机目录>/server.log` 是每个房间的 DS 日志，`process.log` 记录启动输出。房间被回收后保留日志以便排查。`tunnel.log`、`tunnel-error.log` 记录 frpc 状态；大厅运行窗口显示请求异常。`runtime` 中包含短期凭证，不应公开或随玩家包分发。

大厅不可达时先检查公网 `/health`、Caddy 和 frpc；大厅可达但进房失败时检查 UDP 24900–24903 的转发及安全组；版本不匹配时同时更新客户端和 DS。不要在玩家端关闭 TLS 验证来处理证书错误。

自动化验证入口：

```powershell
python -m unittest discover -s server -p test_lobby.py -v
./tools/test-online.ps1
./tools/test-online.ps1 -UI
./tools/test-online.ps1 -UI -Exported
./tools/test-solo.ps1
```

在线测试验证真实 HTTP 分配、4 客户端连续两局及最终物理状态。UI 测试验证创建、列表、房间码、重新加入、错误恢复和凭证拒绝，并在 `build/` 输出界面截图。公网配置生成与真实公网连通是两个验收步骤，后者须在租好节点后执行。
