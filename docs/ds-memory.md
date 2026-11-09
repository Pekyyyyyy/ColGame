# DS 内存排查与资源剥离

2026-11-09 的测量确认：此前约 2 GiB 的占用主要来自服务器加载了客户端视觉资源，不能作为 4 人 DS 必须配置数 GiB 内存的依据。

## 原因

`Windows DS` 预设虽然设置了 `dedicated_server=true` 和对应 feature，但 `export_filter` 仍为 `all_resources`。这使程序无窗口运行，却没有剥离纹理与材质。原来的 DS 和客户端 PCK 都约 60 MiB。

`Session`、角色资源和界面脚本引用了动物动画、头像与界面贴图。动画资源共引用 38 张 PNG，按原始尺寸以 RGBA8 计算约 1620 MiB；部分动画图集为 10252 × 2052 像素，单张展开约 80 MiB。PNG/PCK 的压缩大小不等于加载后的内存需求。

正式 DS 启动期间内存即升至约 2.2 GiB，尚未积累长时间回滚历史。资源剥离前后的同场景对比进一步确认了主要来源。

## 修复

DS 导出预设改为 `export_filter="customized"`，根目录资源模式设为 `strip`。Godot 用保留尺寸等元数据的占位资源替换纹理、材质等视觉数据，场景引用仍有效。做法依据 [Godot 专用服务器导出文档](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_dedicated_servers.html)。

这项修改仅作用于 DS 导出。玩法数据、碰撞形状、120 帧回滚历史和网络协议不变，客户端仍使用完整视觉资源。源码直接使用 `--server` 运行不会应用导出阶段的资源剥离，因此不能用源码进程占用代替发布 DS 的测量。

## Windows 正式 DS 实测

| 指标 | 修复前 | 修复后，同一短测试 |
| --- | ---: | ---: |
| 峰值工作集 | 2292.47 MiB | 120.48 MiB |
| 峰值私有内存 | 2253.50 MiB | 77.29 MiB |
| DS PCK | 62,833,000 字节 | 1,079,396 字节 |

工作集约下降 94.7%。工作集是该进程驻留的物理内存，包含共享或映射页面；私有内存是进程私有提交量。两者都不等于单独的 GDScript 堆。

短测试两次连接正式 DS，每次进入真实倒计时和模拟后退出，验证空房回收与复用。角色为 1 真人客户端加 3 AI。

随后在同一 DS 进程上进行两次连接，每次累计 60 秒有效对局模拟：峰值工作集 **133.22 MiB**，峰值私有内存 **90.41 MiB**，通过空房复用和 256 MiB 私有内存门限。该测试不是长时间、多房间容量保证，也不是 Linux 测量。

## 对现有 Azure VM 的判断

现有 VM 为 2 vCPU、1 GiB，最近检查系统可用内存约 608 MiB。根据修复后的 Windows 发布 DS 占用，单房间演示有明显内存余量，不需要因为原先的 2 GiB 数字就先升级到 4 GiB。

随后在原 VM 部署 Linux DS，4 个 Windows 客户端经公网直连完成两局。采样 DS RSS 为 128244 KiB（约 125 MiB）；大厅和 DS 的 systemd MemoryPeak 为 82296832 字节（约 78.5 MiB），不同统计口径不可直接等同。整机可用内存仍约 558 MiB。现有规格可先承载一个 4 人演示房间，未升级 VM。短测中 DS CPU 约占一个核心的 68%，持续运行的 CPU 积分消耗仍需观察。

## 复现与回归门限

```powershell
./tools/export-windows.ps1 -Dedicated
./tools/test-windows-server.ps1 -SimulationSeconds 60 -MemoryReport build/memory-release-soak.json
```

脚本每 250 ms 采样 DS，保存工作集、私有内存、CPU 时间和连接阶段；默认私有内存超过 256 MiB 即失败，用于发现服务器误带视觉资源等回归。`-MaxPrivateMiB 0` 可关闭门限，排查时应保留报告。

原始对比报告：`build/memory-release-baseline.json`、`build/memory-release-stripped.json`；延长测试报告：`build/memory-release-soak.json`。它们是本地测量产物。
