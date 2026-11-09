# 公网回滚与延迟排查（2026-11-09）

## 测试范围

家中 Windows 运行 DS，通过中央印度 Azure VM 的 frp QUIC 隧道转发。4 个客户端和 DS 在同一台电脑上运行，客户端连接 Azure 公网地址。每次应用测试包含开局、结算、返房和连续两局；这不是跨运营商测试，也不是长时间容量验收。

## 测量结果

| 测量项 | 中位数 | P95 | 样本说明 |
| --- | ---: | ---: | --- |
| 到 Azure 的 TCP 建连 | 124.88 ms | 134.91 ms | 20 次，作为直达云端时延的近似值 |
| 空闲 UDP 公网转发往返 | 239.61 ms | 243.90 ms | 100 次，全部收到 |
| 对局期间 UDP 转发探测 | 240.91 ms | 244.85 ms | 100 次，全部收到 |
| 修改前应用 RTT | 305.09 ms | 444.68 ms | 4 客户端，386 个 netfox RTT 采样 |
| 最终优化后应用 RTT，第一轮 | 284.00 ms | 326.53 ms | 4 客户端，360 个 netfox RTT 采样 |
| 最终优化后应用 RTT，复测 | 289.01 ms | 309.58 ms | 4 客户端，361 个 netfox RTT 采样 |
| 加入参考帧保护后的最终公网测试 | 286.10 ms | 317.05 ms | 4 客户端，364 个 netfox RTT 采样 |

应用 RTT 包含引擎调度和网络消息处理等待，与 UDP 回显探测不是同一指标。每 0.25 秒游戏处理时间采集一次 netfox RTT，样本可能重复同一估计值；它不是逐包 RTT 或输入到画面的延迟。P95 由排序样本的 95% 位置取值。短时 100 次无丢包不能证明长期无丢包。

基线客户端日志有 3 次历史窗口不足、70 次差分参考帧缺失。节流修正后连续两轮公网严格检查均通过，加入参考帧保护后的最终公网测试也通过，两类告警均为 0；DS 和客户端两局结算一致，最终物理位置误差为 0 px。仅修改同步与物理快照的中间版本曾得到零告警，但复测仍出现 58 次历史窗口告警，因此不能将单次通过视为稳定性证明。

## 原因与调整

历史窗口保持 120 帧，网络频率保持 60 Hz，未通过扩大窗口或增加输入延迟隐藏问题。

1. `SpaceRollbackSynchronizer` 原先在每个重演帧发送确认状态。改为逐帧保留本地历史，每次回滚循环只发送最新已确认状态。确认仍等待整个物理空间的玩家输入；结算和声音等可靠事件继续按原有确认帧逐项提交。
2. 客户端处理远端输入时，不再回退到已确认状态之前的输入帧。服务器仍可根据新输入修正历史。
3. `ColGamePhysicsDriver` 原先在上一帧步进完成后、下一帧准备时重复导出相同物理空间。保留步进后的快照，删除下一帧的重复导出，仍为每个重演帧保留物理快照。
4. 补充 ENet 传输统计后发现，4 个客户端的 `PEER_PACKET_THROTTLE` 都曾降到 0，尽管 `PEER_PACKET_THROTTLE_LIMIT` 仍为 32。ENet 根据 RTT 增长主动丢弃不可靠输入，服务器确认帧随之停滞，进一步增加重演开销。改为 `throttle_configure(1000, 32, 0)`，停止按 RTT 随机丢包。缩短采样周期而保留下降速率的中间方案仍出现零发送概率，未采用。
5. 弱网下，发送端仍保留的差分参考帧可能在传输期间被接收端清理。对超过半个历史窗口的 ACK 提前回退到完整快照，预留约 1 秒传输余量；仍使用原有编码器和接收协议。

节流行为和数值含义见 [Godot ENetPacketPeer 文档](https://docs.godotengine.org/en/stable/classes/class_enetpacketpeer.html#class-enetpacketpeer-method-throttle-configure)。最终公网测试中 DS 和客户端的节流值均保持 32。真实丢包、带宽限制及 frp QUIC 拥塞控制仍然存在；修改不会将 UDP 输入变成可靠传输。当前方案适用于最多 4 人、已合并状态发送的演示；扩大规模前需重新测量流量并设计发送预算。

第一轮最终版本测试的约 55 秒内，Azure VM 网卡累计接收约 28.69 MB、发送约 26.94 MB，出入站合计平均约 8.13 Mbit/s。这是整台 VM 的短时统计，包含公网与家中隧道两侧，不能直接当作单个玩家所需带宽，也未覆盖带宽限速场景。

中间版本的回滚循环耗时中位数为 90 ms、P95 为 434 ms；最终版本第一轮为 49 ms 和 66 ms，重演帧数 P95 为 25。这些是多个进程同机运行的墙钟时间，不是纯 CPU 时间，不能视为所有玩家设备的性能保证。严重积压时，引擎不能及时处理消息，导致状态更旧、需要重演更多帧。

## 弱网边界

传输节流修正前，局域网代理注入单向 120 ms 延迟、±30 ms 抖动和 2% 丢包后，4 人两局通过、最终状态误差 0 px，但仍记录到 39 次历史窗口告警。节流修正后窗口告警消失，仍有 1 次差分参考帧过期。加入完整快照回退后，同样条件通过 `-StrictNetwork`：两类告警均为 0，两局最终状态误差 0 px。该次客户端 RTT 中位数 291.19 ms、P95 318.60 ms；主机 RTT 为 0 的样本不参与 RTT 统计。

单机 4 角色、重开，以及局域网 4 人高台和道具两局专项也已通过。短时验证未覆盖持续断网、极端抖动、限速网络、多房间并发或长时间游戏；超过现有历史窗口时仍可能需要完整状态恢复，不能保证任意网络条件下无告警。

Windows 客户端与 DS 已重新导出，构建标识增加 `/net-sync-2`，家中演示包已更新。导出 DS 经公网 HTTPS 大厅和 UDP 转发的界面探针通过创建、房间码、列表、重新加入及无效房间码恢复。源码编辑器需重新运行游戏，分发客户端需使用新版 `dist/windows` 整包。

中央印度转发再回到家中 DS 的线路有约 240 ms 往返底线。后续将 DS 直接部署在云端可减少家中到 Azure 的一段往返；本次未迁移 Linux DS，也未升级云主机配置。更换区域应先实测路由，不应只按地理距离判断。

## 复现与日志

正常托管停止后运行公网测试，结束后恢复托管：

```powershell
./tools/test-public.ps1 -LobbyUrl 'https://gamebrew-peky-74225168233.centralindia.cloudapp.azure.com' -PublicHost '74.225.168.233' -StrictNetwork
python tools/summarize-network.py build
./tools/test-app.ps1 -Players 4 -Latency 120 -Jitter 30 -Loss 2 -StrictNetwork
```

`build/app-0.json` 至 `app-3.json` 包含 RTT、回滚耗时、重演帧数等采样。汇总脚本按 `WARNING:` 行统计告警，避免把 Godot 和 netfox 的重复输出算两次。下一次应用测试会覆盖文件，比较前后版本时先归档。

隧道运行且 24903 没有分配给房间时，可单独探测转发链路：

```powershell
python tools/measure-relay.py --host 74.225.168.233 --samples 100 --output build/relay-measurement.json
```

探针只占用本地 127.0.0.1:24903，并使用随机标记过滤回显请求；不修改 NSG。测试期间勿创建会占用该端口的第四个房间。TCP 22 探测受现有 SSH 来源限制，失败不等于游戏 UDP 不通。

基线保存在 `build/net-baseline`，中间诊断保存在 `build/net-coalesced`、`build/net-watermark`、`build/net-snapshot`、`build/net-impaired` 和 `build/net-throttle-before`。节流修正后的两轮公网报告位于 `build/net-final` 和 `build/net-final-repeat-throttle`，最终弱网报告位于 `build/net-final-impaired-guard`，最终公网报告位于 `build/net-final-public-guard`。这些属于本地测试产物，不提交私钥或隧道凭证。
