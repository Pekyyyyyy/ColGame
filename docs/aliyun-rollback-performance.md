# 阿里云 DS 物理快照优化记录

测试日期：2026-11-10（北京时间）。服务器为阿里云北京轻量服务器，2 vCPU、1 GiB。单房间、4 个 Windows 协议客户端，每次连续两局，每局有效模拟约 7 秒。

## 改动

物理驱动改用 Rapier 0.36.0 的 `cache_state` / `load_cached_state`。旧实现每个重演 Tick 都导出完整 `RustBincode`，恢复时反序列化；新实现直接保留原生内存状态。网络数据格式、60 Tick 频率和 120 Tick 回滚窗口不变。

恢复历史 Tick 后，删除该 Tick 之后的旧预测分支，再顺序保存重演结果。快照保存前清理过期数据，容量限制为历史窗口加 2；开局和退出时清空缓存。快照恢复调用在 `assert` 之外执行，保证 release 导出也执行恢复。

探针新增时间戳、分段最大帧间隔、快照保存/恢复耗时、模拟耗时。原生缓存接口及语义已对照 [Rapier 文档](https://godot.rapier.rs/docs/documentation/serialization/) 和 [固定版本源码](https://github.com/appsinacup/godot-rapier-physics/blob/v0.36.0/src/nodes/state_manager.rs) 核验。

## 公网结果

表中 RTT 聚合四个客户端的样本；回滚耗时来自 DS。Netfox RTT 是时间同步窗口估计，不是逐包 RTT，不能与 ENet 或 Ping 混为同一指标。

| 指标 | 优化前 | 原生快照第一次 | 原生快照第二次 |
| --- | ---: | ---: | ---: |
| DS 回滚耗时中位数 | 19.57 ms | 9.88 ms | 10.29 ms |
| DS 回滚耗时 P95 | 38.72 ms | 68.35 ms | 28.86 ms |
| DS 最长帧间隔 | 216.88 ms | 253.02 ms | 71.34 ms |
| Netfox RTT 中位数 | 30.5 ms | 26.5 ms | 27.5 ms |
| Netfox RTT P95 | 129.5 ms | 106 ms | 112.5 ms |
| ENet RTT 中位数 | 33 ms | 24 ms | 25 ms |
| ENet RTT P95 | 47 ms | 89 ms | 37 ms |

常态回滚耗时降低约 47%–50%，但第一次仍有较大的长帧和 ENet 尾延迟，不能据此声称尖峰已消除。两次不是同时进行的受控实验，主机调度、线路和本机客户端负载均可能影响尾部数据。

第一次原生快照测试的 DS CPU 中位数约为单核心的 88%，优化前约为 92%；DS RSS 采样峰值约 140.5 MiB。快照优化没有消除单线程负载瓶颈。本轮没有重新验证四间满配容量，不能把单房结果外推到四房。

第二次分项采样中，快照保存耗时中位数约 1.96 ms、恢复约 1.13 ms、模拟约 1.79 ms；这些统计是每个回滚循环的汇总，不是单 Tick 耗时。

## 正确性验证

- 原生缓存与二进制恢复的 180 Tick 刚体碰撞、CCD 回放一致，位置误差为 0。
- 本地 DS 四人连续两局通过。
- 本地四人开房测试加入 80 ms 延迟、20 ms 抖动和 1% 丢包后通过。
- 两次公网 DS 四人连续两局通过，五端地图、结算和最终位置一致；最大位置差异约 `9.1e-13` 像素。
- 严格网络检查通过，未发现回滚历史不足和差分引用缺失警告。

原始数据保存在 `build/aliyun-diagnose-baseline`、`build/aliyun-native-cache`、`build/aliyun-native-profile`；本地回归保存在 `build/native-cache-local` 和 `build/native-cache-jitter`。这些目录不纳入 Git。

## 部署状态

优化后的 Linux DS 已部署到阿里云，正式大厅和 Caddy 均运行，探针已停止。公网健康检查返回成功。本次不改协议版本，不需要客户端为兼容服务器而升级；源码客户端也使用原生快照，但已有 Windows 分发包本轮未重新打包。

部署 PCK 的 SHA256：`83307bb11749e47169770296b8171032efa81a928b43a7a35bb4a228eba9ec47`。服务器保留 `ColGameServer.pck.before-native-cache` 作为本次变更前的备份。
