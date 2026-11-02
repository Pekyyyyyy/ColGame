# 地图生成器接入

游戏通过 `ArenaGenerator.generate(context) -> ArenaLayout` 获取地图。默认使用 `CaveArenaGenerator`：固定边界与玩法点位，内部生成不规则实体岩块。算法由 `ColGameMapGenerate.zip` 中的 `linegen.mjs` 迁移为 GDScript，运行时无需浏览器或 Node.js。

## 配置入口

打开 `scenes/main.tscn`，选中 `Main`：

- `map_generator`：指定一个 `ArenaGenerator` 资源，默认 `resources/maps/default_generator.tres`。
- `map_seed`：`-1` 表示每局分配新种子；非负整数表示固定种子。

生成参数位于 `resources/maps/cave_parameters.tres`，可在 Inspector 中调整岩块数量、尺寸、顶点扰动、贴边概率、聚合概率、通道间距、空旷度和重试上限。形状尺寸使用原算法的 1000 单位参考地图，按地图短边等比缩放；通道与玩法预留距离使用实际世界单位。默认 `minimum_passage = 72`，对应 2.25 米。实际间距取配置值与导航安全下限中的较大者；增大角色半径后会同步增加下限。

`resources/maps/default_arena.tres` 是固定边界与点位模板。洞穴生成器替换其中的障碍，保留 8 个玩家出生点、高台、陷阱、怪物及巡逻点；关闭环境或高台后，相应点位和预留区不参与本局生成。需要旧固定地图时，可创建基础 `ArenaGenerator` 资源并指定该模板。

也可在开始房间或下一局前设置 `Session.map_generator`、`Session.map_seed`。实际生成只在房主开始对局时调用，离线模式同样适用。客户端的生成器配置不参与本局地图构建。

## 实现接口

新建继承 `ArenaGenerator` 的 GDScript，再将使用该脚本的资源赋给 `Main.map_generator`：

```gdscript
extends ArenaGenerator

func generate(context: ArenaGenerationContext) -> ArenaLayout:
    var layout := template.duplicate(true) as ArenaLayout
    # 在这里根据 context.seed、player_count、settings 填充布局。
    return layout
```

`context` 包含本局 `seed`、`round_id`、`player_count`、房间 `settings` 的副本，以及从当前默认规则取得的 `body_radius` 和 `navigation_radius`。开启怪物时，导航半径同时覆盖怪物的 14 单位半径。`player_count` 包括真人与 AI，`settings` 包含 `rear_hit`、`environment`、`high_points`、`zone`。固定种子只有在生成器版本、模板、参数和其余输入相同时才适合复现。

`generate` 是同步调用，应返回新布局或 `null`；返回 `null` 时显示失败提示并留在房间。生成器只产出数据，不创建场景节点、不发送 RPC、不在模拟 tick 内运行。随机数必须使用独立实例；洞穴生成器保留了原算法的 Mulberry32，并用 JS 参考向量验证 uint32 运算。

## 原算法迁移

保留径向不规则岩块、旋转拉伸、贴边、沿已有岩块生长、密度自适应和通路冗余筛选。迁移时作了以下调整：

- 保留每块岩体的完整顶点；按实体占据空间，不保留可进入的空心内部。
- 修复不相交包围盒漏检近距离、交叉线段距离不为零，以及贴边后中心未更新的问题。
- 为出生点、怪物与巡逻点、陷阱、高台梯口和普通落点预留空间；缩圈中心预留空地。
- 使用与运行时一致的 16 单位导航栅格，对障碍按导航半径、2 单位余量及半格对角线膨胀。所有可导航单元必须连通，出生点、玩法点位和地图中心必须属于该区域；存在孤立可走区域时拒绝地图。
- 原算法的 7 条路线要求保留为内部两点之间的贪心走廊屏蔽指标，使用原生 `AStarGrid2D` 查路。它不是各出生点之间的竞技公平性证明。
- 默认最多重试 40 次；空旷度、路线数量或连通性不合格时返回 `null`，不再返回未达标的「最好候选」。

碰撞直接使用原始多边形，膨胀结果只用于导航和校验，避免重复扣除角色半径。由于实体语义、玩法预留区和校验方式改变，同一数字种子不会生成与 ZIP 预览完全一致的地图。

岩块之间、岩块与地图边界之间的正间距必须达到有效通路宽度，不再允许窄于玩家直径的装饰缝隙。接触或相交的岩块仍构成实体。导航安全下限为 `2 × (navigation_radius + 2 + 16 / √2) + 16`，在默认半径 14 时约为 70.63 单位，因此默认取 72。最后一个栅格宽度用于容纳通路与网格中心不对齐的情况。

间距规则约束分离岩块及边界；单个凹多边形或相交岩体的局部凹槽不能仅凭该数值判定为通路。最终以膨胀后的导航连通性和实际圆形碰撞体路径检查为准，不把渲染出来的所有细缝都视作可走路线。

`last_report` 提供最近生成的种子、尝试次数、耗时、有效通路宽度 `passage`、空旷度、路线数和是否接受，供测试及调参使用，不进入对局同步。当前仍同步生成；默认参数的种子抽测未显示需要后台任务。若增加密度或重试次数，应重新测量开局耗时。

## 布局数据

`ArenaLayout` 是可保存为 `.tres` 的 Resource。所有坐标使用对局坐标，32 世界单位等于 1 米。默认布局位于 `resources/maps/default_arena.tres`。

| 字段 | 类型 | 用途 |
| --- | --- | --- |
| `bounds` | `Rect2` | 地面范围；四周自动创建边界墙，中心作为缩圈中心 |
| `obstacle_rects` | `Array[Rect2]` | 地面薄板；共同驱动刚体碰撞、视野遮挡、声波反射及导航 |
| `obstacle_polygons` | `Array[PackedVector2Array]` | 实体多边形岩块；`CollisionPolygon2D` 自动分解碰撞形状，并建立同轮廓的光照遮挡 |
| `platforms` | `Array[Rect2]` | 高台范围；沿用现有上下两个梯口及落点规则 |
| `traps` | `Array[Vector2]` | 陷阱中心 |
| `player_spawns` | `Array[Vector2]` | 按参赛槽位分配的出生点；数量不得少于本局参与者数量 |
| `monster_spawns` | `Array[Vector2]` | 怪物起始位置，数量决定怪物实例数 |
| `monster_patrol_points` | `Array[Vector2]` | 怪物共用的循环巡逻点；有怪物时不能为空 |

高点、陷阱和怪物的数组索引就是本局对象编号。布局构建后保持不变；怪物移动、陷阱计时和高台状态仍由原来的回滚系统处理。房间关闭环境或高点规则时，原有规则开关继续控制对应功能。

接入层检查数据格式、有限坐标、有效范围、多边形可三角化、出生点数量和巡逻点是否缺失。`ArenaGeometry` 为生成与玩法查询提供共同的实体几何语义，`ArenaGrid` 为生成校验和运行时导航提供同一栅格规则。

当前连通性校验保证全部可导航单元、玩法点位与中心可达；不保证缩圈每一时刻的最短撤离时间，也不保证多人占位时总能找到下台落点。动态避让和备用落点仍由现有 Gameplay 处理。出生点公平性、拥堵及缩圈体验需要试玩评估。

## 对局加载

1. 房主在房间中调用生成器，校验结果；失败时不开局。
2. 房主可靠发送局号、种子和完整布局数据。网络只传内置 Variant 数据，不传脚本或 Resource 对象。
3. 各端从同一布局创建场景、导航、玩家及怪物，随后初始化物理快照和回滚同步。
4. 各端回报局号及布局摘要；全部匹配后启动原有 5 秒倒计时。旧局确认被忽略，摘要不一致时取消开局并返回房间。
5. 返回房间时沿用停止屏障与历史清理，再销毁旧场景。下一局重新调用生成器。

地图完整数据只在开局时发送。布局格式为 `2`，包含 `PackedVector2Array` 多边形数据；当前会话版本以 `scripts/network/session.gd` 的 `BUILD` 为准。种子用于复现，不要求客户端再次执行相同生成算法。`ArenaLayout` 的摘要用于检查加载数据一致性，不承担反作弊。

`ColGameMatch.build(..., map_layout)` 也接受直接传入的布局，供预览或测试使用；省略布局时使用默认固定地图。运行时复制布局数组，避免资源缓存或生成器持有的引用修改正在进行的对局。

## 验证

```powershell
./tools/test-gameplay.ps1
./tools/test-solo.ps1
./tools/test-app.ps1 -Players 4 -AI 4 -Latency 60 -Jitter 20 -Loss 3
./tools/test-app.ps1 -Players 4 -AI 4 -MapFixture -Latency 60 -Jitter 20 -Loss 3
```

`pcg_probe` 覆盖随机数参考向量、窄缝拒绝、有效间距、全导航区域连通、固定种子复现、8 个出生点与玩法区域可达、开关组合、失败拒绝、多边形传输、实体碰撞、斜面反射、导航边不穿墙、高速碰撞和物理空间恢复重算。生成地图另以玩家的真实圆形碰撞体沿各玩法点位路径执行连续碰撞查询。默认额外抽测 32 个种子；启动 `tests/pcg_probe.tscn` 时传入 `-- --samples=200` 可扩大种子覆盖，传入 `--screenshot` 可输出完整地图预览至 `build/pcg-overview.png`。

离线与普通联机探针直接使用正式 PCG 生成器；联机连续两局使用不同种子，并检查仅房主生成、各端地图摘要一致及最终位置收敛。`map_probe` 和 `-MapFixture` 继续验证自定义矩形布局、动态怪物数量、资源隔离、生成失败、加载确认与旧地图兼容性。
