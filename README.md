# ColGame

GDScript Windows 单人／局域网派对游戏原型，采用俯视 2D 刚体、精灵排序和双高度层呈现 2.5D 场景。支持最多 8 名真人与陪练 AI；包含听声探测、蓄力冲撞、高点、怪物、陷阱和缩圈。角色、声音与 UI 仍为占位素材。

## 开始游玩

1. 使用 Godot **4.7.2** 导入 `project.godot`，等待扫描完成后按 F5。
2. 在主界面选择「开始游戏」，进入「房间设置」。
3. 离线模式选择 AI 数量与规则，点击「进入游戏」。默认 1 人 + 3 个 AI，不占用 LAN 端口。
4. 局域网模式选择「创建房间」或输入房主 IPv4「加入房间」。房主可增减 AI、调整规则；其他玩家准备后，房主点击「进入游戏」。默认 UDP 端口 **24870**。
5. 所有玩家加载完成后统一倒计时 5 秒，倒计时内不接受操作。结算后房主可返回房间设置再次开局。

房间可开关怪物与陷阱、高点、缩圈，以及「仅背部命中可淘汰」。默认采用本次策划的路径命中规则，背击作为可选规则保留。只有房主一人且没有 AI 时，开局自动补入 3 个 AI。

| 输入 | 操作 |
| --- | --- |
| WASD／方向键 | 平面移动 |
| 鼠标 | 独立瞄准；移动不改变瞄准方向 |
| 空格 | 蓄力后直线冲撞 |
| E | 梯口攀登；在高点主动下地 |
| Tab | 淘汰后切换存活玩家视角 |
| F11 | 全屏／最大化窗口 |
| Esc | 返回主界面；房间中会退出连接 |

窗口默认最大化，支持调整大小。`canvas_items + expand` 保持等比显示，页面居中、HUD 贴边，镜头跟随本地玩家或观战对象。物理坐标和视野半径不随分辨率改变。

Windows 导出位于 `dist/windows/`。复制整个目录，保留 EXE、PCK、Rapier DLL 和许可文件的相对位置，再运行 `ColGame.exe`。联机时允许 Windows 防火墙的专用网络访问，各端使用同一份发行包。

## 策划参数配置

项目内的玩法规则、陪练配置、地图生成器、岩块参数、地图布局和 Main 导出参数均使用中文检查器名称。将鼠标悬停在字段名称上，可在原生提示弹窗中查看用途、单位与限制；检查器不显示常驻说明文字。打开 `resources/default_rules.tres` 可调整玩法；选中主场景的 Main 节点，也可通过中文按钮打开常用配置资源。AI 难度和行为风格的下拉选项同样使用中文。

首次更新后，重新打开项目以加载「策划参数中文说明」插件；也可在「项目 → 项目设置 → 插件」中启用它。若分组已变成中文但字段仍显示 Move Speed 等英文名称，说明插件尚未启用。中文名称只影响显示，原有资源字段、默认数值、原生撤销／恢复默认值及资源拖放保持兼容。插件与中文名称映射位于 `addons/designer_inspector/`，悬停说明来自各导出字段上方的 `##` 文档注释；新增导出字段时应同时补齐名称映射和文档注释。

距离通常使用世界单位（32 = 1 米），时间步为 60 步/秒；直接使用秒或参考地图尺寸的字段有单独说明。保存配置后停止游戏并重新运行。正常开局时，四个玩法开关以房间设置为准；联机测试应使用同一份更新后的配置或发行包。

陪练和怪物的无目标游走参数位于玩法规则的「AI 无目标游走」分组，可调整「游走参考步长」和「向中心偏向」。行为树中对应的兜底节点为 `WanderTowardCenter`。

## 当前玩法

世界尺度为 **32 世界单位 = 1 米**，默认地图边界为 36 米 × 36 米，当前使用预生成的 `05-corner-gravel` 候选图。以下数值作为试玩基线，可在 `GameRules` 调整。

| 系统 | 默认行为 |
| --- | --- |
| 冲撞 | 蓄力 0.7 秒，期间不能主动移动、可以瞄准；起冲锁定方向，目标速度 12 米／秒、最多 0.4 秒；首名同层玩家、墙或怪物接触时截停；结束后冷却 4 秒 |
| 淘汰 | 普通推挤不致死；冲撞、怪物有效攻击、陷阱与圈外超时集中结算；同刻互杀允许，最后 1 人获胜，全部淘汰平局 |
| 直接视野 | 地面前方 120°、8 米；有效高点全向 10 米，可越过薄板，仍受边界高墙遮挡 |
| 声波 | 移动门限每角色 0.8 秒；停走不刷新；蓄力立即独立发波。速度 18 米／秒，累计路程 12 米，最多反射 3 次 |
| 探测 | 玩家、怪物、陷阱不反射或吸收声波；对象轮廓固定于接触位置，持续 0.25 秒，前 0.12 秒更亮；同波去重，新波可再次探测 |
| 高点 | 2 个平台、每个平台 2 个梯口；攀爬 1 秒，前后半程分别按出发层／目标层受击；首次登顶启动共享 6 秒窗口，过期强制下地并冷却 20 秒 |
| 怪物 | 2 只地面怪物，沿实际声路追查与截路；高压／卸压／舒缓循环、有限搜索、停追与攻击错峰；无线索且节奏允许时向中心随机游走，身体接触本身不致死 |
| 陷阱 | 4 个固定陷阱；玩家进入后预警 0.8 秒、生效 0.2 秒、重置 5 秒；重置后仍有人时重新完整预警 |
| 缩圈 | 前 60 秒稳定，随后按策划阶段收缩；240 秒安全区为空，圈外连续 3 秒淘汰，回圈清零，高处与攀爬也计时 |
| 结果 | 显示胜者／平局、各玩家淘汰数、生存时间和死因；死亡后仅观战存活者实际视野 |

关闭缩圈可用于练习，保留约 243 秒回合上限；上限时多人存活按平局处理。默认开启缩圈时通过最终空安全区收束。

声纹使用稀疏短线束和碰墙短轮廓。128 条查询路径用于探测，绘制预算独立限制为最多 8 枚可感知波，其中脚步最多 4 枚；脚步约 16 条可见线束、蓄力 32 条，强事件优先。减少绘制不删除有效声波或怪物听觉。远端声波沿路径抵达观察者后才显示和播放定位提示。

怪物预警锁定方向 0.8 秒，攻击范围长 1.2 米、宽 0.8 米，持续 0.2 秒，之后恢复 0.8 秒。近身发现距离暂取 1.5 米。陷阱触发区与危险区均为 1.2 米正方形，以角色圆形半径参与接触判断。多来源同 tick 死亡只记一次，显示原因暂按玩家冲撞、陷阱、怪物、圈外的优先级；同刻共同命中的玩家各记一次淘汰。

完整原案梳理及未定产品细节见 [gameplay-requirements.md](docs/gameplay-requirements.md)。当前规则是可调整的实现取值，不代表数值平衡已定稿。

## AI 与模块

陪练使用 Beehave 2.9.3 行为树，按《AI 行为策划案 v1.3》实现直追、截路、绕侧和拉扯偏好。支持三档难度、延迟感知、有限瞄准转速、8 秒证据记忆、回声快照、目标评分、有限调查、冲空后整理和提前回圈。根据后续试玩要求，没有玩家线索时改为向中心随机游走。主机默认每 6 tick 决策，只生成普通 `PlayerCommand`；回滚消费已记录输入，不重新决策。环境怪物使用独立的 Beehave 树，节奏、预算、记忆、攻击错峰、停追与游走落点全部进入世界回滚快照。树结构、调参、DebugView 和验证入口见 [AI 实现说明](docs/ai-behavior.md)。

| 入口 | 职责 |
| --- | --- |
| `scripts/main.gd` | 将页面命令、会话、规则配置和对局连接起来 |
| `scripts/ui/game_ui.gd` | 主界面、设置、房间、HUD 和结算；只接收快照并发出命令 |
| `scripts/network/session.gd` | 离线／ENet、房间设置、准备、加载和退出屏障 |
| `scripts/network/rapier_rollback_driver.gd` | 全空间恢复和唯一手动物理步进 |
| `scripts/network/space_synchronizer.gd` | 统一输入提交下界、无输入对象同步、最终确认快照 |
| `scripts/game/player_actor.gd` | 移动／蓄力／冲刺／攀爬／淘汰状态、施力、冷却和高度 |
| `scripts/game/world_simulation.gd` | 平台、怪物行为、陷阱、圈外计时和声路听觉；统一 tick 状态 |
| `scripts/game/monster_actor.gd` | 怪物刚体与占位攻击表现 |
| `scripts/game/match.gd` | 首次接触、批量死亡、主机确认事件、观战和结算 |
| `scripts/map/` | GDScript 岩块生成器、候选图库、布局数据与共用几何／导航校验 |
| `scripts/game/arena.gd` | 根据布局创建地图、碰撞、遮挡、梯口／落点与原生导航 |
| `scripts/game/simple_ai.gd` | 主机陪练输入决策 |
| `scripts/ai/`、`scenes/ai/` | Beehave 行为树、感知、导航、战术叶节点与怪物叶节点 |
| `resources/ai/default_bot_profile.tres` | 陪练难度、个性、决策频率、记忆、调查、整理与战斗距离参数 |
| `scripts/presentation/` | 可替换 ActorView、视野、音频和声纹 |
| `resources/default_rules.tres` | GameRules 参数和角色表现场景 |
| `resources/maps/` | 默认布局与生成器资源 |
| `resources/ui_theme.tres` | 共享原生 Theme |

物理参与者在整个回合内保持稳定；死亡关闭碰撞但不删除节点。地面玩家与怪物不能穿过高台，上层角色受平台边沿约束。梯口按 E 后完成 1 秒攀爬；过程中只忽略平台实体和边沿碰撞，仍按当前高度受击。高点过期按同批预留的分离落点安排下地，优先原入口，无空位时沿梯口外侧扩展备用落点；落点避开墙体和地图边界，全部被占时等待空位后继续下台。

地图扩展入口为 `ArenaGenerator.generate(context) -> ArenaLayout`。默认从 `resources/maps/candidates/` 的候选图库中选图；当前仅保留 `05-corner-gravel`。房主选图后同步完整布局，各端加载一致后开局。`resources/maps/default_generator.tres` 保留为从 `MapGenerate` 迁移的动态岩块生成器，可在需要每局现场生成时手动指定。接口、图库重新生成和接入步骤见 [map-generation.md](docs/map-generation.md)。

## 依赖与回滚约定

| 组件 | 锁定版本 |
| --- | --- |
| Godot | 4.7.2，Compatibility |
| netfox / extras / internals | 1.35.3 |
| Godot Rapier Physics 2D | 0.36.0，单精度 Windows x64 |

GDScript 项目无需 .NET SDK。依赖已在 `addons/`，来源、校验值和许可见 [dependencies.lock.json](dependencies.lock.json) 与 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

- 房主拥有角色、世界状态和 AI 输入；客户端只拥有本人输入。AI 使用负数 ID，不参与连接屏障。
- 网络模拟为 60 Hz。关闭 Rapier 空间自动步进，按「恢复空间 → 应用同步状态与输入 → 世界规则 → 玩家和怪物施力 → 单次物理步进 → 接触结算 → 记录」执行。
- Rapier 发行包实际使用 `StateManager2D.export_state(space, "RustBincode") / import_state(space, data)`。空间快照仅用于本地回滚，不跨机器传输 RID。
- 无输入的环境同步器使用最新状态推进回滚起点；其权威发送也必须等待全体玩家输入。世界状态通过 Godot 原生 DEFLATE 压缩为不可变字节数组，避免历史引用被改写及过大报文。
- 移动、蓄力可预测；死亡、计分和胜负等待主机确认。预测／确认蓄力使用同一事件 ID，回滚不重复播放声音或效果。
- 结算可靠发送已确认 tick 的最终快照，各端统一冻结，再显示结果。返回房间先停止所有模拟，待停止屏障和旧包排空后重建。
- 插值只改变玩家显示属性。可信 LAN 的隐藏对象状态仍在客户端，视野不承担信息防作弊。
- 适配层依赖固定版本 netfox 组合接口；升级须重跑验证。不保证超过 120 tick 历史窗口的长时间网络停顿恢复。

## 更换角色表现

在 `default_rules.tres` 的 `actor_view_scene` 指定以 `ActorView` 为根的场景。默认使用几何占位，也提供 `SpriteActorView` 和 `TimelineActorView` 适配器。动作名为 idle、move、charge、dash、climb、dead，素材不全时按适配器规则退回 idle／静止表现。

`present(state)` 按模拟 tick 取样；`play_event(event)` 去重播放一次性效果。动画结束信号不得修改玩法。名字、粒子等附属节点放在同一受光照限制的表现树内。

## 验证与导出

PowerShell 7.4+，仓库根目录：

```powershell
$env:GODOT_BIN = 'Godot 4.7.2 控制台程序完整路径'
./tools/bootstrap.ps1
./tools/test-gameplay.ps1
./tools/test-gameplay.ps1 -Probes performance_probe
./tools/test-m0.ps1
./tools/test-solo.ps1
./tools/test-presentation.ps1
./tools/test-app.ps1 -Players 4 -AI 4 -Latency 60 -Jitter 20 -Loss 3
./tools/test-app.ps1 -Players 8
./tools/test-app.ps1 -Players 4 -PlatformFixture -Latency 60 -Jitter 20 -Loss 3
./tools/test-app.ps1 -Players 4 -AI 4 -MapFixture -Latency 60 -Jitter 20 -Loss 3
./tools/test-session.ps1 -AI 2
./tools/export-windows.ps1
```

首次导出缺少模板时运行 `./tools/export-windows.ps1 -DownloadTemplates`，脚本校验官方模板并提取 Windows x64 版本。日志、截图及测试报告写入忽略目录 `build/`。实际结果和复现范围见 [validation.md](docs/validation.md)。

持续对局卡顿的定位、8 AI CPU 基准和声波／寻路缓存边界见 [性能检查](docs/performance.md)。地图默认通路间距为 72 世界单位（2.25 米），并检查全部可导航区域连通，参数及适用边界见 [地图生成说明](docs/map-generation.md)。

本机多进程验证不能代替真实多机 LAN 验收。当前不含主机迁移、战中加入、互联网匹配、可破坏场景、关节或复杂技能系统。音频为可区分的占位音色，未实现真实混响、绕射或干涉。真人可读性、AI 难度、3–5 分钟体验目标、正式素材和 Wi-Fi 手感仍需试玩调整。
