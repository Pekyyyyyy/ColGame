# HEY，BUMP 项目交接

当前 Godot 编辑器打开的游戏工程为 `E:\gamejam\ColGame1\ColGame`，入口为 `project.godot` 指向的 `scenes/main.tscn`。`E:\gamejam\ColGame` 是先前聊天工作区的独立旧原型。

## 2026-11-09 玩家命数与安全区复活

- 备战大厅的「房间规则」新增「玩家命数」，默认 1，房主只能选择 1–5 的整数。`scripts/ui/offline_lobby.gd` 绘制选项，`scripts/network/session.gd` 校验并同步设置，`scripts/main.gd` 将设置写入当局 `GameRules`。真人和陪练 AI 每局都以所选命数开始，HUD 显示剩余命数与等待复活状态。
- 所有原有淘汰原因都从 `scripts/game/match.gd` 统一扣一命。尚有命数时，约 1 秒后从安全区内的可行走点复活。优先随机选择与所有仍在场真人和 AI 的距离超过声波范围的点；否则在安全区内最大化到最近参与者的距离。没有合法落点时继续等待。只有最后一命才记录淘汰、计分和切换观战。剩余命数和复活时刻纳入回滚，随机选择由对局种子、角色 ID 和倒地时刻确定。
- 使用 Godot 4.7.2 在 E 盘副本运行 `tools/test-gameplay.ps1 -Godot <控制台程序> -Probes lives_probe,rules_probe,map_library_probe`。新增命数探针验证扣命、声波距离、安全区最远点回退、无合法点等待及最终淘汰。离线房间界面探针验证五个整数选项、拒绝非法值及剩余命数显示。临时 `offline_lives_integration.tscn` 通过正式离线房间开局并实跑 AI 冲撞、扣命和安全区复活，日志在 `E:\desktop\codex\.tmp\ColGame-player-lives-20261109\offline_lives_integration.log`。按用户要求仅进行了离线验证。
- `gameplay_probe` 的撞墙冲撞断言和 `items_probe` 的道具踢击断言在改动前的副本也复现失败，未纳入本次修复。

## 2026-11-09 障碍物参考高度

- 美术参考按 32 世界单位／米统一取值。绿色低障碍 0.5 米（16 单位），黄色高障碍 2.5 米（80 单位），两处平台面 1.5 米（48 单位），如需把边界做成可见墙体则用 3.0 米（96 单位）。数值未写入游戏规则。
- `resources/default_rules.tres` 的常规击退抬升峰值上限是 48 单位。`scripts/game/terrain_knockback_body.gd` 的飞越弧线项峰值为 18–48 单位，计入最多 48 单位的进入抬升后理论上限为 75 单位。低障碍参考值低于弧线项的最低峰值，高障碍参考值高于组合上限。平台高度取与实际约 1.55–1.58 米的占地边长相近的美术尺度，现有平台判定使用逻辑层 1。
- 交付 `E:\codex\生成图像_按批次归档\20261109_090148_HEY_BUMP障碍物参考高度\images\manual-01_障碍物参考高度.png`。已核对与上一张标注图的地图区域和障碍 ID 像素一致。可用 `E:\desktop\codex\.tmp\ColGame-reference-heights-20261109\label_reference_heights.py` 按上一节的原图、运行时布局和源 JSON 生成。

## 2026-11-09 实际对局地图与障碍物高度

- `resources/maps/map_library_generator.tres` 将「手工场地 01」作为离线及局域网对局的唯一地图。`scripts/map/map_generate_reader.gd` 读入 `resources/maps/prebuilt/manual-01.json`，将编辑器坐标转换到 1152 × 1152 世界单位，裁切边缘地块并调整两个平台位置。运行时包含 9 块低障碍、13 块高障碍、2 处高台和 4 段地图边界碰撞体。当前实现没有为这些对象定义垂直高度数值。
- 使用 Godot 4.7.2 Compatibility 在 E 盘副本 `E:\desktop\codex\.tmp\ColGame-live-map-20261109\project` 运行 `live_map_capture.tscn`。场景通过正式地图生成器及 `ColGameMatch.build` 构建默认布局，在 1152 × 1152 的 SubViewport 截图。截图省去玩家视野遮罩、HUD 和移动角色，保留游戏绘制的地形、平台、陷阱及初始道具。布局指纹为 `672213b8c47cb4408a1b9c49bafc3f1ffb26b371c0e014cbd68b36e581578fd0`。
- 交付目录为 `E:\codex\生成图像_按批次归档\20261109_083055_HEY_BUMP游戏实机地图\images`。`manual-01_游戏原图.png` 为 1152 × 1152，`manual-01_障碍物高度标注.png` 为 1740 × 1435。标注使用原地图障碍 ID。已核对各 ID 所在多边形的游戏原图颜色，并验证编号和引线以外的地图像素与原图一致。
- 复现时从副本以 `E:\godot\Godot_v4.7.2-stable_win64_console.exe --path <副本路径> --audio-driver Dummy res://live_map_capture.tscn -- <E盘批次原图路径> <E盘layout.json路径>` 启动渲染，成功标志为 `CAPTURE PASS`。用同批工作目录 `label_capture.py` 依次传入原图、运行时 `layout.json`、`manual-01.json` 和标注图路径，需要 Pillow 与 Windows 微软雅黑字体。
- 玩家尺寸与默认背击是旧原型之前的改动。当前游戏工程的碰撞半径仍为 11.2 世界单位。`resources/default_rules.tres` 中背击为开启，实际开局由 `scripts/network/session.gd` 的房间默认值覆盖，当前房间默认关闭。本次地图核查只读取游戏代码与资源。

## 2026-11-09 游戏设计 One Page

- 基于本工程 README、本地《碰撞游戏玩法策划案》、当前源码和 Git 记录，简写 Game Jam 单页模板除「灵感」外的 12 栏。已实现里程碑以提交日期为准，四人实机试玩日期待安排。
- 交付 `E:\desktop\codex\ColGame\outputs\HEY BUMP One Page.docx`。原始模板在 `E:\BaiduNetdiskDownload\One Page 模版参考.docx`。使用 Word 导出 PDF 后逐页查看，确认单页双栏、文字完整，第 10 栏保持空白。本次只验证文档，未运行对局。
- 从项目根目录使用 Codex 捆绑 Python 执行 `E:\desktop\codex\.tmp\HEY-BUMP-one-page-20261109\fill.py <模板完整路径> <交付完整路径>` 可复现。脚本需 lxml，成功时输出文档路径并通过模板及保留部件一致性检查。
