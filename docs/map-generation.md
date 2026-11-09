# 预生成地图与击退地块

离线和局域网每局固定使用「手工场地 01」（`manual-01.json`），更换种子或连续开局都不会改变地图。「边角砾场」作为旧资源保留。房主应用房间开关后，同步完整布局和摘要。客户端据此创建碰撞、光照遮挡、导航、高台和玩法点位。

| 文件 | 用途 |
| --- | --- |
| `resources/maps/map_library_generator.tres` | `map_paths` 和 `labels` 按索引登记地图及其显示名称 |
| `resources/maps/prebuilt/05-corner-gravel.tres` | 已制作好的岩块布局 |
| `resources/maps/prebuilt/manual-01.json` | MapGenerate v1 手工地图，由 `scripts/map/map_generate_reader.gd` 读取 |
| `resources/maps/prebuilt/default_arena.tres` | 固定测试模板 |
| 同名 PNG、SVG | 地图预览 |

## 手工地图的转换

编辑器坐标按地图边长等比换算到 1152 × 1152 世界单位，即 36 米见方。读取器使用每块障碍的顶点轮廓，将伸出边界的部分裁掉，并保留地块类型和 `blocksSight` 标记。当前地图有 9 块绿色低障碍、13 块黄色高障碍，全部沿用编辑器设置的通视属性。两类地块均阻挡普通地面移动、道具滚动和声波，AI 寻路绕开这些地块。旧图的岩块沿用其原有行为。

`manual-01` 保留编辑器给出的 4 个出生点及两个高台的尺寸。为了让梯口和下台候选点可达，第一座高台向上微调 24 世界单位，第二座向左微调 16 世界单位。读取器从连通地面补足 8 个玩家出生点，并选取 2 个怪物出生点、4 个巡逻点和 4 个陷阱点。几何中心被地形占据时，缩圈和无目标游走使用最近的可达中心。房间关闭高台或环境玩法时，房主在本局布局副本中移除相应点位。

## 观战机位

手工地图的 `cameras` 按源文件顺序读入，每项的 `x`、`y` 和 `r` 与地形使用同一缩放比例。缺少单独的 `r` 时使用地图的 `cameraRadius`。`manual-01` 有 6 个机位，按 C1～C6 顺序切换：C1、C2、C5 的覆盖半径为 237.6 世界单位，C3、C4、C6 为 316.8 世界单位。`obstaclesBlockCamera` 决定可遮挡视线的地块是否限制镜头观察和空投选点。

原生布局可在 `ArenaLayout.spectator_cameras` 中填写位置和半径，通过 `camera_shadows` 开关控制遮挡。「边角砾场」配有 3 个机位。没有机位的旧布局使用地图中心，半径为短边的 30%。

## 撞击行为

- 地面角色或怪物受到冲撞击退，在击退窗口内碰到绿色低障碍时，沿当前推力方向寻找远侧可落脚的位置。整条路径须避开高障碍、普通岩块、平台基座和地图边界。落点有效时，刚体位置逐步移至远侧，画面按抛物线抬高，落地后恢复地面碰撞。被淘汰角色的冲撞滑行也可以触发飞越。
- 遇到黄色高障碍时，由实际物理接触截停法向速度，并在墙面播放一次撞击反馈。远侧没有安全落点时，绿色障碍也会挡住击退。普通走动和主动冲刺均按实体障碍结算。
- 飞越起止步、起点、落点和击退方向参加回滚。布局摘要包含地块标记、可玩中心、机位和摄像机遮挡开关。当前协议使用格式 4，本地读取器也支持格式 2 和 3 的旧布局。联机各端须使用同一版本。

## 更换固定地图

1. 把 `ArenaLayout` 的 `.tres` 或 MapGenerate v1 的 `.json` 放入 `resources/maps/prebuilt/`。
2. 在 `map_library_generator.tres` 中替换 `map_paths` 唯一的资源路径和对应的 `labels` 名称。保留单个条目即可固定地图。
3. 更新固定地图的测试预期，检查连续开局、8 人点位可达性和真实击退。Windows 导出预设会随包附带此目录下的 JSON 源文件。

```powershell
./tools/test-gameplay.ps1 -Probes map_library_probe,map_probe,terrain_probe
./tools/test-app.ps1 -Players 4 -Latency 60 -Jitter 20 -Loss 3
```
