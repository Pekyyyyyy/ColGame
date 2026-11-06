# 预生成地图

本目录用于集中保存已经制作完成的地图。Godot 运行时只读取可直接加载的 `ArenaLayout` 资源。

| 文件 | 类型 | 用途 |
| --- | --- | --- |
| `05-corner-gravel.tres` | `ArenaLayout` | 当前地图图库使用的可运行地图 |
| `default_arena.tres` | `ArenaLayout` | 固定地图模板与测试基准 |
| `manual-01.json` | MapGenerate 源文件 | 待后续读取器接入的编辑器源数据 |
| `manual-01.png` | 预览图 | 供查看，不参与碰撞和导航 |
| `manual-01.svg` | 矢量预览 | 供查看和文档使用，不参与碰撞和导航 |

`manual-01.json` 目前尚未转换成 `ArenaLayout`。后续读取器需要处理坐标缩放、越界障碍裁切、高台尺寸、出生点数量和环境点位。
