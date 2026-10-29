# ColGame

以 GDScript 为主的 Windows 单人 / 局域网派对游戏原型。使用 2D 刚体和俯视精灵表现实现 2.5D 观感，支持最多 8 名真人与 AI 角色自由混战。

目前包含离线单人、简单 AI、创建/加入房间、准备、移动、冲刺背击、确认计分、视野遮挡、定位声波、结算和再次开局。角色和声音仍为可替换的占位素材。

## 运行

1. 使用 Godot **4.7.2** 导入 `project.godot`，等待资源扫描完成，按 F5。
2. 单人选择“单人开始 · 3 个 AI”，直接进入对局。使用 `OfflineMultiplayerPeer`，无需连接服务器、开放端口或等待其他玩家。
3. 联机时，房主选择“创建房间”；其他玩家输入房主的局域网 IPv4，选择“加入房间”。默认 UDP 端口为 **24870**。真人玩家准备后，由房主开始。大厅可添加或移除 AI，真人与 AI 合计最多 8 名；只有房主时也能开局，自动补入 3 个 AI。
4. WASD 或方向键移动，空格冲刺，F11 切换全屏，Esc 退出房间。移动决定朝向；停止时保留朝向。
5. 冲刺有效期内撞到对手背部可击杀。默认背部扇区为 100°；正面和侧面碰撞只产生物理推挤。多人同一 tick 击杀同一目标时，目标只死亡一次，参与者各计一次击杀。
6. 最后一名存活者获胜；同时淘汰或超时仍有多人存活时平局。默认每局上限 120 秒。

Windows 导出产物位于 `dist/windows/`。复制**整个目录**到另一台 PC，然后运行 `ColGame.exe`；EXE、PCK 和 Rapier DLL 必须放在一起。使用联机模式时允许 Windows 防火墙的专用网络访问。两端应使用相同版本和规则资源。

默认以最大化窗口启动，也可调整窗口大小。采用 Godot 原生 `canvas_items + expand` 等比适配，菜单居中、提示贴底；对局镜头随宽高比调整并保持地图居中，不拉伸角色、不改变物理坐标或视野半径。1280×720 是设计坐标，不是固定输出分辨率。

## 依赖与首次导入

| 组件 | 固定版本 | 用途 |
| --- | --- | --- |
| Godot | 4.7.2 | Compatibility 渲染器、原生 UI、ENet |
| netfox / extras / internals | 1.35.3 | 网络时钟、输入、回滚、校正、显示插值 |
| Godot Rapier Physics 2D | 0.36.0，单精度，Windows x64 | 刚体求解与空间保存/恢复 |

GDScript 项目无需 .NET SDK；本机 .NET 版编辑器和标准版导出运行时均已验证。依赖已放在 `addons/`，包括 Windows x64 预编译 DLL、原始许可和脚本 UID。下载来源及 SHA-256 见 [dependencies.lock.json](dependencies.lock.json)，发行许可说明见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

首次克隆可在 PowerShell 7.4 或更高版本运行：

```powershell
$env:GODOT_BIN = '你的 Godot 4.7.2 控制台程序完整路径'
./tools/bootstrap.ps1
```

脚本校验引擎版本和 Rapier DLL，并执行两次导入。首次扫描第三方全局类时，Godot 可能先输出资源 UID 或类解析信息；第二次导入必须没有脚本错误。也可向每个工具脚本传入 `-Godot <路径>`。

## 代码入口

| 位置 | 职责 |
| --- | --- |
| `scripts/main.gd` | 连接房间、对局、UI 的命令和信号 |
| `scripts/network/session.gd` | ENet、玩家列表、准备、加载屏障、退出与回合切换 |
| `scripts/network/rapier_rollback_driver.gd` | 整个空间的保存、恢复和手动步进 |
| `scripts/network/space_synchronizer.gd` | 所有接触参与者共同决定权威状态的发送时机 |
| `scripts/game/player_command.gd` | 本地输入；动作使用递增请求序号 |
| `scripts/game/simple_ai.gd` | 主机 AI 的视听感知、巡逻、绕障和背击请求 |
| `scripts/game/arena.gd` | 静态地图、碰撞和原生 AStarGrid2D 导航 |
| `scripts/game/player_actor.gd` | 施力、冲量、tick 动作状态和冷却 |
| `scripts/game/match.gd` | 收集接触、批量判定、确认事件、计分和结果 |
| `scripts/presentation/` | ActorView、序列帧/时间轴适配器、视野、音频、声波 |
| `scripts/presentation/echo_pulse.gd` | 线状声波的原生碰撞查询、反射路径和传播进度 |
| `scripts/ui/game_ui.gd` | 主菜单、大厅、HUD、结算页 |
| `resources/default_rules.tres` | 运动、冲刺、背部角度、视野、声音和表现场景 |
| `resources/ui_theme.tres` | 共享原生 Theme |
| `tests/`、`tools/` | 有针对性的验证场景和运行脚本 |

UI 只接收快照和发出命令，不持有刚体或同步器。表现只读取 `ActorState`；显示插值只修改独立显示属性，不写回碰撞位置。

## AI 临时规则

- 主机每 12 tick（约 0.2 秒）更新一次 AI 决策。没有目标时巡逻；看到视野内且未被墙遮挡的对手后，尝试绕到背后，在距离和冷却允许时请求冲刺。
- AI 接收已确认的声音事件，在听觉范围内记住声源位置约 3 秒并前往调查。丢失视野后只保留最后位置，不持续追踪隐藏对手。
- 绕障使用 Godot 原生 [AStarGrid2D](https://docs.godotengine.org/en/stable/classes/class_astargrid2d.html)，为角色半径预留墙边空间。当前导航和视线检查依据地图的静态矩形障碍；更换地图时需同步更新障碍数据。
- AI 和玩家使用相同的移动、质量、冲刺冷却、背击和死亡规则。AI 只生成 `PlayerCommand`，不直接移动刚体或判定击杀。输入由主机拥有，客户端接收同步；回滚重算使用已记录输入，不再次决策。
- 这是可玩性验证用的简单对手。暂未加入难度等级、复杂躲避或战术规划。决策间隔、记忆时间和冲刺距离集中在 `simple_ai.gd` 顶部，运动与感知参数继续使用 `GameRules`。

## 物理与回滚约定

- 房主拥有角色状态、AI 输入和对局结果；各客户端只拥有自己角色的 Input 节点。AI 使用独立负数角色 ID，其输入权限始终属于主机 1，不冒充网络连接。
- 网络模拟 60 Hz。Rapier 空间自动步进关闭，仅在 netfox 的回滚模拟阶段推进；重算会额外执行历史 tick，这是预期行为。
- 驱动先恢复整个空间，再让各同步器应用权威状态和输入，最后统一施力、步进、收集接触并记录结果。
- 本机 v0.36.0 发布包实际暴露的是 `StateManager2D`，需要设置 `root_node`，通过 `export_state(space, "RustBincode")` / `import_state(space, data)` 保存和恢复。未启用上游旧的 `rapier_driver_2d.gd.off`。
- 空间快照只用于本地回滚，不跨机器传输 RID。各端通过主机状态纠偏，不依赖跨机器逐位一致。
- 接触会影响整个空间，因此主机重算时标记所有参与刚体需要重录；权威发送与不可逆事件采用全体玩家输入提交进度的共同下界。丢失输入沿用 netfox 的历史/预测处理，输入包附带冗余历史。
- 死亡、计分和结算只接受主机确认。事件 ID 在回合内去重；预测冲刺和确认冲刺共用 ID。角色死亡后停止碰撞，但节点保留到回合结束。
- 所有端先创建同步 RPC 接收节点，再确认加载完成。加载和停止屏障只统计真人连接，AI 不需要连接确认。此后才发送状态，模拟从约定的未来 tick 开始。
- 结算停止时钟和物理，保留接收节点。多人返回大厅时等待全体停止确认及一个历史窗口，让晚到数据排空，再销毁旧回合并启动新的时钟；只有本机时下一帧即可切换。
- 适配器依赖固定版本 netfox 的组合接口及 Mutations API；升级依赖时应先重跑 M0。当前范围不包含超出 120 tick 历史窗口的网络停顿恢复保证。

## 更换角色表现

在 `default_rules.tres` 的 `actor_view_scene` 中指定以 `ActorView` 为根脚本的场景。无需修改运动、判定或网络代码。

- 默认 `scenes/actor_view.tscn` 使用几何占位绘制。
- 序列帧可使用 `SpriteActorView`，添加名为 `AnimatedSprite2D` 的子节点，并提供 idle、move、dash、dead 动画。
- 骨骼/时间轴可使用 `TimelineActorView`，添加名为 `AnimationPlayer` 的子节点，使用相同动作名；内部可自行组织 Skeleton2D。
- `present(state)` 根据模拟 tick 取样播放进度；`play_event(event)` 处理一次性效果。不得用动画结束信号改变玩法状态。
- 新增名字、粒子或其他附属表现时，应放在同一受光照限制的表现树内，避免为远端角色使用不受光照的材质。

默认直接视野为 **60°、160 世界单位**，角度和距离可在规则资源中调整。只有本地玩家创建视野光源；墙体使用 LightOccluder2D。AI 读取相同的视野配置。当前客户端持有隐藏对象状态，视野不承担信息防作弊。

声纹采用向外传播的短线束。通过 Godot 原生 `intersect_ray` 查询静态碰撞体，生成碰墙反射路径；线段按累计路程前进，抵达墙面后才出现反射，并短暂标出碰撞位置。脚步较弱，冲刺更密、更远，死亡声纹为红色。该方向参考 [Dark Echo 的声音可视化介绍](https://steamcommunity.com/app/368650/)。

默认脚步为 16 条射线，冲刺为 32 条；传播速度为 380 世界单位/秒，最大路程为 500，基础拖尾长度为 18，最多反弹 2 次，每次反射保留 45% 的线段亮度。移除了线束泛光，并降低脚步亮度。同时最多显示 8 次脉冲，其中脚步最多 4 次；同一角色的脚步声纹最短间隔为 0.7 秒，新的脚步替换旧的脚步，冲刺等强事件优先保留。视觉节流不减少声音播放、不修改 AI 听觉事件。

声纹到达存活角色时，按角色圆形碰撞范围检测接触；命中射线在接触处停止，并为本地观察者的对手显示约 0.28 秒的暖色短弧。短弧固定在命中时的位置，不跟随隐藏目标，不显示名字、朝向或完整角色。使用 `Geometry2D.segment_intersects_circle` 检查相对运动，覆盖敌人在两帧之间穿过波前的情况。每次脉冲对同一角色只产生一次反馈，并设置跨脉冲的短冷却，避免密集闪烁。

参数集中在 `GameRules` 的 `Sound visualization` 分组。墙体路径仅在发出声纹时查询一次；移动角色接触按显示位置逐帧检测，重绘使用批量线段。声纹不改变物理、伤害或同步状态；回滚及重复确认继续按事件 ID 去重。

当前实现的是静态地图上的声纹几何反射，以及移动圆形角色的声纹接触反馈。空间音频仍使用占位音色和距离衰减，AI 听觉仍使用声音事件位置与距离；未实现音频反射延迟、绕射或干涉。

## 验证

```powershell
./tools/test-m0.ps1
./tools/test-solo.ps1
./tools/test-presentation.ps1
./tools/test-app.ps1 -Players 2 -AI 2
./tools/test-app.ps1 -Players 8
./tools/test-app.ps1 -Players 4 -Latency 60 -Jitter 20 -Loss 3
./tools/test-session.ps1
./tools/test-session.ps1 -AI 2
```

另有单机 `tests/physics_probe.tscn`（空间恢复、三体推挤、墙体和高速 CCD）、`tests/rules_probe.gd`（背部判定边界）、`tests/visibility_probe.tscn`（需要图形渲染的视野采样）。完整结果、复现命令和待验证项目见 [docs/validation.md](docs/validation.md)。

测试只覆盖关键判定、恢复、事件去重和真实多进程流程。没有为简单 UI 编写镜像测试。日志、JSON 和截图写入被忽略的 `build/`。

## 导出

```powershell
./tools/export-windows.ps1 -DownloadTemplates
```

首次下载约 1.19 GB 的官方模板并校验 SHA-256，只解出 Windows x64 模板。已有模板时可省略 `-DownloadTemplates`。导出为标准 GDScript 运行时，无需 .NET；脚本同时附带引擎和插件许可。

## 首版范围

支持 Windows x64、可信局域网、8 个玩家刚体和静态地图。客户端退出会取消当前对局并返回大厅；房主退出会关闭房间。不包含主机迁移、战中加入、互联网匹配、可破坏场景和关节。

本机多进程验证不能代替两台 PC 的实际局域网验收。正式素材、音效、UI 美术、真实 Wi-Fi 手感和长时间稳定性仍需后续联调。
