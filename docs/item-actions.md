# 道具与技能效果

## 框架选型

项目使用 Godot 4.7.2、GDScript 和 netfox。现有 `PlayerCommand` 记录输入序号，`PlayerActor` 在回滚模拟中消费输入，冲撞冷却用截止 tick 表示。道具需要沿用这条时间线。

| 方案 | 与项目的适配 |
| --- | --- |
| **Godot State Charts 0.22.5（已接入）** | 状态、转换和触发条件都能在编辑器内配置。场景接收显式事件，适合由现有对局模拟触发。项目模板只使用即时转换。[上游手册](https://derkork.github.io/godot-statecharts/usage/nodes) |
| Godot Gameplay Systems 0.20.5 | 自带道具和能力资源，但此版能力容器用 Godot `Timer` 驱动冷却，接入回滚需要适配计时。上游也建议新项目考虑其 GDExtension 能力系统。[能力容器源码](https://github.com/OctoD/godot-gameplay-systems/blob/0.20.5/addons/godot_gameplay_systems/attributes_and_abilities/nodes/ability_container.gd) · [上游说明](https://github.com/OctoD/godot-gameplay-systems) |
| GodotGAS | 提供属性、叠层、标签和编辑器工具。当前需求只涉及简单道具，其主机权威预测仍在上游路线图中。[官方资产页](https://store.godotengine.org/asset/indiegamedad/godotgas/) |

## 在编辑器中配置即时效果

1. 在「文件系统」中右键 `res://scenes/actions/instant_action.tscn`，新建继承场景并保存为道具场景。
2. 选中根节点，在「使用效果」数组中添加具体的 `GameplayActionEffect` 资源。数组顺序就是执行顺序。同类道具可复用效果脚本，在各自资源中调整数值。
3. 新机制需要一个继承 `GameplayActionEffect` 的具体脚本。用 `class_name` 注册后即可在检查器中创建。效果参数使用 `@export` 并补齐中文字段映射和提示。实现 `apply(user, tick)`，在当前模拟步内完成结算。共享资源只存配置，各玩家的可变状态由角色或世界持有。
4. 如需增加使用条件，可为 `StateChart/Phases/Available/Use` 配置 Guard。使用事件通过条件后进入 `Applying`，按顺序执行效果，然后回到 `Available`。条件拒绝、效果列表为空或含有空项时，`try_use` 返回 `false`，所有效果都跳过。

## 观战空投

玩家淘汰后按 Tab 或 Shift+Tab 循环切换地图机位，左键点击当前镜头内的地面发起空投。系统从响饵罐、探路铃中等概率抽取一件，在点击处周围 32 世界单位（1 米）内寻找视野可见且地面可达的落点。选点失败时 HUD 提示重新选择，本次保留投放机会。

补给默认下落 0.6 秒，落地后存活玩家可空手靠近拾取，再按 E 使用。每名观战者成功投放后各自冷却 12 秒，切换机位沿用该计时。可在道具规则的「观战空投」分组调整冷却、落点偏移和下落时间。

## 响饵罐与探路铃

每局按同步的地图种子在可达地面随机投放一批道具，默认每名参赛者对应两件。空手靠近时自动拾取范围内通路畅通的最近一件。按 G 将道具放回脚下，其他角色可以立即拾取，丢弃者走出拾取范围再返回即可捡回。

在可用梯口按 E 优先攀登，在高点按 E 下地。在其余地面位置（包括冷却中的梯口）按 E 开始使用道具，同时扣除道具并发出一次脚步声。准备期间可以瞄准，移动、冲撞和攀爬输入会被丢弃。角色站定 18 步后仍存活才会部署道具。

- **响饵罐**的初投速度为 8 米/秒，主动冲撞击飞速度为 12 米/秒，减速度为 4 米/秒²，反弹保留 80% 速度。罐停下后继续发声 2 秒。首次投出立即发声，其后每 0.8 秒一次。撞击刷新运动周期，同一次冲撞只能击飞同一罐一次。怪物按实际声路接收诱饵线索，实际攻击命中可摧毁罐体。普通回声显示玩家样式，直接视野和探路铃能识别罐体。[响饵罐策划案 v1.1](https://mcnp22j48wda.feishu.cn/docx/TfL0dTFbvoBFnkxKfrAcsOLcnAh)
- **探路铃**放置完成立即发首波，持续 20 秒。每道波只向实际扫到的地面玩家和陪练提供快照，从接触目标起保留 0.75 秒。迟到的接收者只获得剩余时间。玩家冲撞或怪物攻击命中可摧毁装置，已发出的波继续传播。探测波不引怪。道具声波的速度为 18 米/秒，总路程为 12 米，最多反射 3 次。[探路铃策划案 v1.1](https://mcnp22j48wda.feishu.cn/docx/Pi3YdIYoYoQJW8xlj9Pcuq4Ynee)

探路铃的周期读取 `GameRules.sound_interval_ticks`，与本局玩家脚步同频。当前默认资源设为 60 步（1 秒）。要试玩策划案中的 0.20 秒基线，可将该字段改为 12 步，罐的假脚步间隔独立配置。

## 道具与陷阱美术

场景、道具栏和道具试验场共用项目已有的 `assets/Arts/` 原画。运行时通过 `WorldPropArt` 创建裁切图集，去除透明边距，不修改原始 PNG 或 SpriteFrames 资源。铃铛的 5 帧摇摆使用共同裁切区域，保持落点和比例一致。相关贴图已开启 mipmap，在游戏尺寸下使用线性过滤。

| 对象 | 状态与素材 |
| --- | --- |
| 响饵罐 | 地面拾取使用 `base`；投出和停止后使用 `fall`，运动时轻微滚摆，停止后保留寿命进度环 |
| 探路铃 | 地面拾取和道具栏使用 `base`；部署后按发声周期采样 `shake`；确认被破坏后显示 `broken`，在 0.45 秒内淡出 |
| 陷阱 | 待机使用 `base`；预警时增加暖色边框、脉冲和进度圈；生效时使用 `attack` 和红色危险区域；冷却时显示暗色 `base` |

`scripts/presentation/world_props.gd` 只读取世界快照绘制，不决定拾取、运动或伤害。陷阱危险区域仍为 38.4 × 38.4 世界单位，预警、攻击和重置时长保持原有规则。破坏事件携带 `item_kind`，收到主机确认后才显示残留图像，重复事件不重播。所有场景素材继续受直接视野与光照遮挡限制；回声探测继续绘制轮廓，不显示完整原画。

`tools/test-presentation.ps1` 包含 `props_probe`，生成 `build/props-art.png` 和 `build/props-hud.png`，分别用于检查各状态的图像和道具栏布局。

## 编辑器与回滚

两种部署场景位于 `scenes/actions/rattle_can.tscn` 和 `scenes/actions/scout_bell.tscn`。玩法数值在 `resources/items/default_item_rules.tres` 中集中配置。每局共用两个事件驱动的动作实例。角色快照记录持有物、准备截止步和已消费的命令序号，世界快照记录拾取物、活动装置、发声时刻及冲撞去重信息。回合结束清除道具和在途效果。

**TODO（技能）** 技能栏和授予逻辑可复用同一动作入口。遮视粉、随机事件与技能消耗等待独立策划案。

## 复现测试

- `./tools/test-gameplay.ps1 -Probes items_probe,action_probe` 验证自动拾取与丢弃、梯口交互优先级、使用准备、中断、真实蓄力冲撞停罐、再次击飞、滚动与反弹、破坏优先级、声路、局部辨伪、怪物攻击承诺和快照重放。
- `./tools/test-app.ps1 -Players 4 -ItemsFixture -Latency 60 -Jitter 20 -Loss 3` 连续运行两局四人联机测试。两个远端玩家自动拾取，按 G 换掉手中的道具，再按 E 分别使用罐和铃。测试核对各端的事件 ID、发生步、发声坐标和最终携带状态。
