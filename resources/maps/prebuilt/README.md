# 预生成地图

运行时地图池登记在上一级的 `map_library_generator.tres`。

| 文件 | 用途 |
| --- | --- |
| `05-corner-gravel.tres` | 地图池中的「边角砾场」 |
| `manual-01.json` | 地图池中的「手工场地 01」，保留绿色低障碍和黄色高障碍 |
| `manual-01.png`、`manual-01.svg` | 编辑器预览 |
| `default_arena.tres` | 固定测试布局 |

更新 JSON 后重启对局程序即可读取新的布局。坐标换算、点位补全、击退飞越和地图登记步骤见[地图读取说明](../../../docs/map-generation.md)。
