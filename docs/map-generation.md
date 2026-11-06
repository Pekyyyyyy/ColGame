# 预生成地图读取

Godot 项目当前不再包含动态地图生成算法。运行时由 `MapLibraryGenerator` 从 `resources/maps/prebuilt/` 选择已经制作并验证的 `ArenaLayout`，再由房主把完整布局同步给所有客户端。

## 目录约定

| 路径 | 内容 |
| --- | --- |
| `resources/maps/prebuilt/` | 所有预生成地图、预览和 MapGenerate 导出源文件 |
| `resources/maps/prebuilt/*.tres` | 可由 Godot 直接加载的 `ArenaLayout` |
| `resources/maps/prebuilt/manual-01.json` | MapGenerate 编辑器源文件，后续由专用读取器转换 |
| `resources/maps/prebuilt/manual-01.png` | 位图预览，不参与玩法 |
| `resources/maps/prebuilt/manual-01.svg` | 矢量预览，不参与玩法 |
| `resources/maps/map_library_generator.tres` | 运行时地图图库与显示名称 |

`default_arena.tres` 保留为固定地图模板和测试基准。当前可运行图库包含 `05-corner-gravel.tres`。

## 运行时流程

1. 房主调用 `MapLibraryGenerator.generate(context)`。
2. 图库根据 `map_seed` 和局号选择一张 `ArenaLayout`。
3. 按房间规则移除不需要的高台、陷阱和怪物点位。
4. 布局通过 `ArenaLayout.validation_error(player_count)` 后进入加载流程。
5. 房主同步完整布局，各客户端使用相同数据创建碰撞、导航、声波和玩法点位。

生成器接口仍为 `ArenaGenerator.generate(context) -> ArenaLayout`。`MapLibraryGenerator` 是当前默认实现；如果后续增加 JSON 读取器，也应实现同一接口。

## 地图数据格式

`ArenaLayout` 的坐标单位是世界单位，32 世界单位等于 1 米。

| 字段 | 类型 | 用途 |
| --- | --- | --- |
| `bounds` | `Rect2` | 地图边界与安全区中心 |
| `obstacle_polygons` | `Array[PackedVector2Array]` | 阻挡移动、视线和声波的多边形实体 |
| `obstacle_rects` | `Array[Rect2]` | 阻挡移动、视线和声波的矩形障碍 |
| `platforms` | `Array[Rect2]` | 高点平台、梯口和落点 |
| `traps` | `Array[Vector2]` | 陷阱中心 |
| `player_spawns` | `Array[Vector2]` | 玩家出生点，数量不能少于本局人数 |
| `monster_spawns` | `Array[Vector2]` | 怪物出生点 |
| `monster_patrol_points` | `Array[Vector2]` | 怪物巡逻与生成净空参考点 |

布局构建后只读。每局复制一次，生成器或源资源不能修改正在运行的布局。

## 新增预生成地图

目前需要把地图转换成 `.tres` 后放入 `resources/maps/prebuilt/`，再登记到 `map_library_generator.tres`：

1. 把地图资源放入 `resources/maps/prebuilt/`。
2. 在 `map_paths` 中添加 `res://resources/maps/prebuilt/<name>.tres`。
3. 在 `labels` 的相同索引处添加显示名称。
4. 运行 `map_library_probe`，确认地图对目标人数有效且玩法点位可达。
5. 在多局流程中确认所有客户端使用相同布局摘要。

图库多于一张时，根据种子和局号选择并避免连续两局重复。只有一张地图时允许连续使用。

## MapGenerate 同步

MapGenerate 导出的 PNG 和 SVG 是预览，JSON 是编辑器源文件。当前 `manual-01.json` 尚未直接加载，原因包括：

- 编辑器使用 1000×1000 参考坐标，需要决定是否缩放到 Godot 世界尺寸。
- 障碍轮廓可能伸出地图边界，需要在导入时裁切并重新验证。
- `high` 和 `low` 障碍需要确定 Godot 的碰撞与遮挡语义。
- MapGenerate 高台尺寸较小，而现有梯口和落点机制需要更大的平台范围。
- JSON 只有 4 个出生点，但房间最多支持 8 名参与者。
- JSON 没有陷阱、怪物出生点和巡逻点。

后续读取器应读取项目内的 `resources/maps/prebuilt/*.json`，转换成 `ArenaLayout` 后再交给现有图库。导出后的游戏不能依赖项目外的 MapGenerate 目录。

## 验证

```powershell
./tools/test-gameplay.ps1 -Probes map_library_probe,map_probe
./tools/test-solo.ps1
```

图库探针检查多张地图选择覆盖、8 人布局有效性、房间规则处理和玩法点位可达性。`map_probe` 继续验证布局资源隔离、网络数据往返、碰撞、导航、声波、生成失败和加载摘要一致性。
