# HEY，BUMP 项目交接

当前 Godot 编辑器打开的游戏工程为 `E:\gamejam\ColGame1\ColGame`，入口为 `project.godot` 指向的 `scenes/main.tscn`。`E:\gamejam\ColGame` 是先前聊天工作区的独立旧原型。

## 2026-11-09 实际对局地图与障碍物高度

- `resources/maps/map_library_generator.tres` 将「手工场地 01」作为离线及局域网对局的唯一地图。`scripts/map/map_generate_reader.gd` 读入 `resources/maps/prebuilt/manual-01.json`，将编辑器坐标转换到 1152 × 1152 世界单位，裁切边缘地块并调整两个平台位置。运行时包含 9 块低障碍、13 块高障碍、2 处高台和 4 段地图边界碰撞体。当前实现没有为这些对象定义垂直高度数值。
- 使用 Godot 4.7.2 Compatibility 在 E 盘副本 `E:\desktop\codex\.tmp\ColGame-live-map-20261109\project` 运行 `live_map_capture.tscn`。场景通过正式地图生成器及 `ColGameMatch.build` 构建默认布局，在 1152 × 1152 的 SubViewport 截图。截图省去玩家视野遮罩、HUD 和移动角色，保留游戏绘制的地形、平台、陷阱及初始道具。布局指纹为 `672213b8c47cb4408a1b9c49bafc3f1ffb26b371c0e014cbd68b36e581578fd0`。
- 交付目录为 `E:\codex\生成图像_按批次归档\20261109_083055_HEY_BUMP游戏实机地图\images`。`manual-01_游戏原图.png` 为 1152 × 1152，`manual-01_障碍物高度标注.png` 为 1740 × 1435。标注使用原地图障碍 ID。已核对各 ID 所在多边形的游戏原图颜色，并验证编号和引线以外的地图像素与原图一致。
- 复现时从副本以 `E:\godot\Godot_v4.7.2-stable_win64_console.exe --path <副本路径> --audio-driver Dummy res://live_map_capture.tscn -- <E盘批次原图路径> <E盘layout.json路径>` 启动渲染，成功标志为 `CAPTURE PASS`。用同批工作目录 `label_capture.py` 依次传入原图、运行时 `layout.json`、`manual-01.json` 和标注图路径，需要 Pillow 与 Windows 微软雅黑字体。
- 玩家尺寸与默认背击是旧原型之前的改动。当前游戏工程的碰撞半径仍为 11.2 世界单位。`resources/default_rules.tres` 中背击为开启，实际开局由 `scripts/network/session.gd` 的房间默认值覆盖，当前房间默认关闭。本次地图核查只读取游戏代码与资源。
