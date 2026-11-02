# 地图生成器接入

游戏通过 `ArenaGenerator.generate(context) -> ArenaLayout` 获取地图。默认使用 `MapLibraryGenerator`，从预生成候选图库中选择一张并应用房间规则。候选图由 `CaveArenaGenerator` 生成；该算法由 `MapGenerate/linegen.mjs` 迁移为 GDScript，生成阶段无需浏览器或 Node.js。

## 配置入口

打开 `scenes/main.tscn`，选中 `Main`：

- `map_generator`：指定一个 `ArenaGenerator` 资源，默认 `resources/maps/map_library_generator.tres`。
- `map_seed`：`-1` 表示每局分配新种子；非负整数表示固定种子。

候选图库位于 `resources/maps/map_library_generator.tres`，通过 `map_paths` 引用 `resources/maps/candidates/` 中的独立地图。当前仅保留 `05-corner-gravel`；图库多于一张时会根据 `map_seed` 和局号选择，并避免连续两局重复同一张。`resources/maps/default_generator.tres` 保留为动态洞穴生成器，可在需要每局现场生成时手动指定。

重新生成本地候选库时，使用 Godot 运行 `res://tools/map_library_builder.tscn`。构建器中的 `ACTIVE_STYLE_SLUGS` 决定实际生成的风格；当前只生成 `corner-gravel`。生成后写入候选资源、图库和 `build/map-library-candidates/` 下的预览与报告。`resources/maps/cave_parameters.tres` 仍控制默认动态生成器：形状尺寸使用原算法的 1000 单位参考地图，按地图短边等比缩放；通道与玩法预留距离使用实际世界单位。默认 `minimum_passage = 57.6`，对应 1.8 米；默认空旷度目标为 50%–72%，有 6% 的容差只用于满足路线冗余要求的候选。

`resources/maps/default_arena.tres` 是固定边界与点位模板。洞穴生成器替换其中的障碍，保留 8 个玩家出生点、高台、陷阱、怪物及巡逻点；关闭环境或高台后，相应点位和预留区不参与本局生成。候选图库在选图后会再次根据房间规则移除对应点位。需要旧固定地图时，可创建基础 `ArenaGenerator` 资源并指定该模板。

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

保留径向不规则岩块、凸包化、旋转拉伸、贴边、四边补位、沿已有岩块生长、密度自适应、通路冗余筛选、略微超限候选和确定性清障修复。迁移时作了以下调整：

- 保留每块岩体的完整顶点；按实体占据空间，不保留可进入的空心内部。
- 修复不相交包围盒漏检近距离、交叉线段距离不为零，以及贴边后中心未更新的问题。
- 为出生点、怪物与巡逻点、陷阱、高台梯口和普通落点预留空间；缩圈中心预留空地。
- 使用与运行时一致的 16 单位导航栅格，对障碍按导航半径、2 单位余量及半格对角线膨胀。出生点、玩法点位和地图中心必须属于同一可达区域。
- 原算法的 7 条路线要求保留为内部两点之间的贪心走廊屏蔽指标，使用原生 `AStarGrid2D` 查路。走廊屏蔽半径与新版外部实现一致，但它不是各出生点之间的竞技公平性证明。
- 默认最多重试 100 次；正常候选必须满足连通、空旷度和路线冗余。全部随机尝试均未达标时，从玩家出生点向中心清除整块挡路岩体，再按同一导航半径复检。清障图只保证玩法点位连通，不保证仍有 7 条路线，报告中以 `repaired` 标记。

碰撞直接使用原始多边形，膨胀结果只用于导航和校验，避免重复扣除角色半径。由于实体语义、玩法预留区和校验方式改变，同一数字种子不会生成与 ZIP 预览完全一致的地图。

岩块间距筛选允许窄于玩家直径的封闭缝隙；连通性再由膨胀栅格检查。`minimum_passage` 不是任意曲面局部宽度的数学保证。

`last_report` 提供最近生成的种子、尝试次数、耗时、空旷度、路线数、已放置岩块数、是否清障和是否接受，供测试及调参使用，不进入对局同步。当前仍同步生成；若增加密度或重试次数，应重新测量开局耗时。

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
| `monster_patrol_points` | `Array[Vector2]` | 历史巡逻参考点，保留生成净空与连通校验；有怪物时不能为空。当前游走不逐点访问 |

高点、陷阱和怪物的数组索引就是本局对象编号。布局构建后保持不变；怪物移动、陷阱计时和高台状态仍由原来的回滚系统处理。房间关闭环境或高点规则时，原有规则开关继续控制对应功能。

接入层检查数据格式、有限坐标、有效范围、多边形可三角化、出生点数量和巡逻点是否缺失。`ArenaGeometry` 为生成与玩法查询提供共同的实体几何语义，`ArenaGrid` 为生成校验和运行时导航提供同一栅格规则。

当前连通性校验保证玩法点位与中心可达；不保证缩圈每一时刻的最短撤离时间，也不保证多人占位时总能找到下台落点。动态避让和备用落点仍由现有 Gameplay 处理。出生点公平性、拥堵及缩圈体验需要试玩评估。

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

`pcg_probe` 覆盖随机数参考向量、距离回归、固定种子复现、8 个出生点与玩法区域可达、开关组合、确定性清障修复、多边形传输、实体碰撞、斜面反射、导航边不穿墙、高速碰撞和物理空间恢复重算。默认额外抽测 32 个种子；启动 `tests/pcg_probe.tscn` 时传入 `-- --samples=200` 可扩大种子覆盖，传入 `--screenshot` 可输出完整地图预览至 `build/pcg-overview.png`。

离线与普通联机探针使用正式候选图库；联机连续两局使用不同种子，并检查仅房主选图、各端地图摘要一致及最终位置收敛。单张图库允许两局使用同一布局；多张图库和动态生成器仍检查换图。`map_probe` 和 `-MapFixture` 继续验证自定义矩形布局、动态怪物数量、资源隔离、生成失败、加载确认与旧地图兼容性。
