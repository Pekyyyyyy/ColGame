ColGame Windows 独立服务器（DS）

运行环境：Windows x64。保留本目录 EXE、PCK、Rapier DLL 与 licenses 的相对位置。

1. 双击 ColGameServer.exe，或在 PowerShell 中运行：
   .\ColGameServer.exe --log-file server.log
2. 日志出现「DS listening UDP 24870 | max players 4」后，服务器已开始监听。
3. 客户端选择「开始游戏 → 联机 · 加入房间 / DS」，填写服务器 IP。
   本机测试填写 127.0.0.1，局域网测试填写服务器的局域网 IPv4。
4. 首位加入的玩家担任房间管理员。其他玩家准备后，由管理员点击「进入对局」。
5. 结算后，管理员点击「返回房间」。其他玩家重新准备后可以再次开局。

真人和 AI 合计最多 4 席。DS 本身不占席位。
管理员退出后转交其他真人。全部真人离开后清空房间设置，服务器继续监听。
对局中玩家掉线会取消本局并返回房间；暂不支持断线重连或中途加入。

自定义端口：
   .\ColGameServer.exe --log-file server.log -- --port=24871
客户端地址填写：服务器IP:24871。

联机需允许所选 UDP 端口通过 Windows 防火墙；公网部署还需配置路由器端口转发或云安全组。
服务端和客户端必须使用同一版程序。退出服务器会断开全部客户端。
本版仅支持 Windows；Linux 包和跨平台验证尚未提供。

已知边界：多名客户端在同一次网络轮询中同时断开时，Godot ENet 可能记录
「Unable to send packet on channel 0, max channels: 0」。测试中房间仍成功清空并保持监听；
该底层退出转发日志尚未消除，不能将其视为已验证的无错误同时退出。
