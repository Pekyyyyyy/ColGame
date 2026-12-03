# 2026-11-21 联机卡顿诊断归档

本目录保存代码基线 `8c68ecd2757a02cf5aef9c3e0c4b918a58718e47` 上的诊断结论、有效样本和探针。先阅读 [诊断报告](diagnosis.md)。这些结果用于定位回滚开销，不表示问题已经修复，也不能替代公网长局验收。

## 保存内容

| 文件 | 用途 |
| --- | --- |
| `diagnosis.md` | 当次结论、证据与后续排查方向 |
| `summary.json` | 当次六组基础对照的逐进程统计，保留原始数值 |
| `samples/local-*/app-*.json` | 八组有效本地实验的原始结构化报告，可重新计算统计 |
| `samples/local-*/analysis.json` | 当次已生成的聚合结果；部分无延迟组没有该文件 |
| `analyze.py` | 复查 JSON 中的结算、地图、最终位置和有效对局性能样本 |
| `app_profile.gd`、`app_profile.tscn`、`run-local.ps1` | 使用当前检出代码运行独立 DS 与本机客户端的基线探针 |
| `cpu-profile/`、`cloud-cpu.json` | 独立 CPU 探针和从当次云端日志提取的结构化结果 |

未归档生产房间日志、导出包、用户数据目录、缓存或无效的晚配置通道实验输出。原文件集中保存在工作区根目录的 `archives/2026-12-03/build/ai-stutter-20261121/`。报告中的实验目录在本归档中位于 `samples/` 下。样本内的玩家编号是本机自动化探针生成的 ENet peer ID，不是真人账号。

原始生产日志没有纳入仓库，因此无法仅凭本归档复核当时的日志检查。历史 `analysis.json` 的 `runtime_errors: 0` 是当次检查记录。重新运行分析时，缺少配套日志会输出 `runtime_errors: null`，不视为零错误。

## 复查已有样本

需要 Python 3.10+，不需要额外 Python 包。从仓库根目录执行：

```powershell
python ./docs/diagnostics/ai-stutter-20261121/analyze.py
```

新结果写入已忽略的 `build/ai-stutter-review/`，不覆盖归档。可只检查某一组：

```powershell
python ./docs/diagnostics/ai-stutter-20261121/analyze.py local-2-2-latency40
```

`consistency_issues` 应为空，`max_position_error` 应为 0。该组客户端回滚均值应为 20.771 ms，P95 为 38 ms。脚本沿用原分析的 60 Hz 起点换算和 P95 取样方法。

## 重新采集本机基线

需要 PowerShell 7.4+、Godot 4.7.2 控制台程序和已导入的项目。设置 `GODOT_BIN`，或传入 `-Godot`。探针使用 UDP 25140；注入延迟时还使用 25141。同一时间只运行一组，确保端口空闲。

```powershell
./docs/diagnostics/ai-stutter-20261121/run-local.ps1 -Players 2 -AI 2 -Latency 40 -Jitter 10
```

成功时显示 `PROFILE COMPLETE` 和报告目录。默认报告写入 `build/ai-stutter-review/local-...-时间戳/`；可用 `-ReportDirectory` 指定尚不存在的目录。探针失败时保留日志并停止自己启动的进程。按终端输出找到目录后，可分析新报告：

```powershell
python ./docs/diagnostics/ai-stutter-20261121/analyze.py --input-root ./build/ai-stutter-review local-报告目录名
```

新采样反映当前检出代码和当前机器，不能期待耗时与历史数据相同。历史分通道实验依赖的同步源码改动已撤回，因此运行入口不提供 `SplitChannels`，也不能单独重现该实验。

独立 CPU 探针场景为 `res://docs/diagnostics/ai-stutter-20261121/cpu-profile/ai_cpu_temp.tscn`。它运行四个角色（两个 AI）、900 Tick、前 60 Tick 预热，并增加声音与世界重放负载。它不包含完整网络回滚；新的本机结果也不代表当次云端机器结果。

探针每局只采集约 7 秒有效模拟，AI 在前 5 秒运行，随后停止以比较最终状态；无头运行不包含 GPU 和实际音频播放开销。完整限制见诊断报告。
