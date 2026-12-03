# HEY，BUMP 项目交接

当前工程为本仓库根目录下的 `project.godot`，入口为 `scenes/main.tscn`。GitHub 仓库为 `https://github.com/Pekyyyyyy/ColGame`。下文保留历史交接记录，其中的绝对路径和临时测试副本路径仅代表当时的环境，不作为当前工作目录。

## 2026-11-09 陪练攻击性

- 正式资源 `resources/ai/default_bot_profile.tres` 将开局、中段和后期的单次近身接战概率设为 65%、90%、98%，沿用 30／90／120／150 秒曲线节点。主动脱战目标距离为 4.5 米，脱离 1 秒，随后等待 1 秒即可再次挑战同一目标。冷却恢复距离缩至 3 米，攻击机会重试间隔缩至 0.2 秒。
- `scenes/ai/bot_tree.tscn` 在脱战和绕侧前判断可见的正面冲撞机会。满足同层、射程、路径、冷却与安全条件即可发起冲撞。背击模式下，正面命中会击退对手。侧面遇敌且需要背击时，`scripts/ai/leaves/combat_position.gd` 比较两侧路线并逐段绕背。冷却期间达到恢复距离后横移。联机标识为 `ai-1.8-frontal-impact`。配置和行为说明见 `docs/ai-behavior.md`。
- 测试副本为 `E:\desktop\codex\.tmp\ColGame-bot-aggression-20261109\project`。使用 Godot 4.7.2 运行 `tools/test-gameplay.ps1 -Godot <控制台程序> -Probes ai_probe,wander_probe,platform_probe` 和 `tools/test-solo.ps1 -Godot <控制台程序>`。AI 169 项、游走 105 项、高塔 776 项及 4 人离线两局通过。AI 探针验证正面优先、正面击退、绕背淘汰、冷却横移、接战曲线和重试窗口。两项按标准难度断言的旧用例显式加载标准档，改动前日志为副本上一级的 `baseline-ai_probe.log`。
- 同一副本运行 `tools/test-app.ps1 -Godot <控制台程序> -Players 2 -AI 2 -ReportDirectory build/frontal-impact-app`，双端加两名陪练完成两局，结果一致，最终位置误差 0 像素。离线和联机探针顺序运行，以便共用默认测试端口。

## 2026-11-09 战斗 HUD 文字复验

- 当前工程的 `scripts/ui/game_ui.gd` 在空手 E 槽将「道具栏」与「交互」统一为 15 号字，常规对局的左下角操作说明已移除。观战状态和菜单通知继续使用各自的提示。圈外倒计时的字号按条幅高度缩放，覆盖超宽窗口。
- 在 `E:\desktop\codex\.tmp\ColGame-hud-caption-cleanup-20261109\project` 使用 Godot 4.7.2 非无头依次运行 `res://tests/presentation_probe.tscn`、`res://tests/props_probe.tscn`、`res://tests/spectator_probe.tscn`。副本内仅重定向截图路径，三项均通过。演示探针验证 960 × 540、1920 × 1080、1024 × 768、1728 × 720 四种窗口的字号、操作说明与圈外条幅。
- 复现可从测试副本运行 `E:\godot\Godot_v4.7.2-stable_win64_console.exe --path <副本路径> --audio-driver Dummy --log-file <E盘日志路径> res://tests/presentation_probe.tscn`，以 `PRESENTATION PASS` 为成功标记。日志在副本上一级，文件名以 `_probe-final-source.log` 结尾。实渲染截图见 `E:\codex\生成图像_按批次归档\20261109_184042_HEY_BUMP战斗文字复验\images`。


## 2026-11-09 高塔个人冷却

- `scripts/game/world_simulation.gd` 保留共享使用窗口和安全下台流程，按高塔与玩家 ID 存储冷却截止时间。窗口结束时给登顶过的玩家（包括提前离场的玩家）与当时需要强制下台的玩家记冷却。未使用该塔的玩家可在下台完成后攀登。陪练感知读取自己的冷却。联机标识更新为 `platforms-4`。
- `scripts/presentation/perception.gd` 在直接可见的塔中央绘制白色圆环，只读取本地玩家的剩余冷却，从顶部顺时针擦除。观战及结算时隐藏。正式规则为共享使用 5 秒、个人冷却 25 秒。
- 使用 Godot 4.7.2 在 `E:\desktop\codex\.tmp\ColGame-tower-cooldowns-20261109\project` 副本运行 `tools/test-gameplay.ps1 -Godot <控制台程序> -Probes platform_probe` 和 `tools/test-app.ps1 -Godot <控制台程序> -Players 4 -PlatformFixture`。高塔专项 776 项断言通过，四端两局状态一致，最终位置误差 0 像素。陪练登塔和道具交互的聚焦用例通过。
- 同一副本非无头运行 `res://tower_visual_probe.tscn`，使用手工场地 01 和正式规则核对本地完整圆环、半环、到期消失，以及仅远端玩家冷却时塔面像素无变化。截图在 `E:\codex\生成图像_按批次归档\20261109_181225_HEY_BUMP高塔冷却核查\images`。
- 全量道具、玩法与 AI 探针分别遇到既有的连续踢罐、撞墙冲击和瞄准转速断言。三个失败均在同目录的 `baseline` 副本复现。

## 2026-11-09 舒缓追查距离

- `MonsterStrategy.selected` 在舒缓期间及尚未结束的舒缓轮次中，只选择距怪物 3 米内的线索。该距离也约束诱饵优先级和路线失败后的备用线索。近身攻击仍通过行为树优先分支处理 1.5 米内同层无遮挡的玩家，即使怪物正在停追或停听。联机标识为 `ai-1.7-calm-range`。
- 使用 Godot 4.7.2 在 `E:\desktop\codex\.tmp\ColGame-calm-range-20261109\project` 运行 `tools/test-gameplay.ps1 -Godot <控制台程序> -Probes monster_calm_runtime_probe,wander_probe`。怪物专项 53 项通过，覆盖追查距离边界、线索离开范围后停追，以及停追期间近身攻击造成淘汰。游走专项 105 项通过。`tools/test-app.ps1 -Godot <控制台程序> -Players 2 -AI 2` 完成双端两局，最终位置误差 0 像素。全量 `ai_probe` 的陪练瞄准转速断言与 `map_probe` 的地图清理断言均在同目录的改动前 `baseline` 副本复现。

## 2026-11-09 战斗提示与圈外条幅

- `scripts/ui/game_ui.gd` 将 E 槽的「道具栏」「交互」统一为 15 号及相同描边，移除左下角的战斗操作说明。观战机位与空投状态使用原有独立显示逻辑。
- 圈外倒计时移入顶部警告贴图的红色条幅。警告贴图按窗口完整铺展，文字按条幅安全区重新布局并按尺寸选择字号。「等待复活」在原状态区显示。
- 在 `E:\desktop\codex\.tmp\ColGame-hud-caption-cleanup-20261109\project` 用 Godot 4.7.2 非无头运行 `res://tests/presentation_probe.tscn`、`res://tests/props_probe.tscn` 和 `res://tests/spectator_probe.tscn`，三项通过。四种窗口尺寸验证倒计时在条幅内，截图位于 `E:\codex\生成图像_按批次归档\20261109_181335_HEY_BUMP圈外倒计时条幅\images`。

## 2026-11-09 道具槽双行文字

- `scripts/ui/game_ui.gd` 在空手 E 槽内居中排列「道具栏」和「交互」。现行字号见上节。持有道具时两行一起切换为道具图标。沿用原槽位和 HUD 尺寸。
- 在 `E:\desktop\codex\.tmp\ColGame-item-caption-20261109\project` 用 Godot 4.7.2 非无头运行 `res://tests/presentation_probe.tscn` 和 `res://tests/props_probe.tscn`，均通过。已检查实渲染截图 `E:\codex\生成图像_按批次归档\20261109_180829_HEY_BUMP道具栏双行文字\images\echo-1920x1080.png`。

## 2026-11-09 缩小右下角战斗 HUD

- `scripts/ui/game_ui.gd` 以右下角为枢轴将 E 道具栏和 Space 冷却区统一等比缩到 85%。图案、文字与道具图标一起缩放，右边距 24、下边距 28 保持原值。
- 在 `E:\desktop\codex\.tmp\ColGame-scale-action-hud-20261109\project` 用 Godot 4.7.2 非无头运行 `res://tests/presentation_probe.tscn` 和 `res://tests/props_probe.tscn`，均通过。四种窗口尺寸校验缩放和边距，实渲染截图位于 `E:\codex\生成图像_按批次归档\20261109_180318_HEY_BUMP右下HUD缩小\images\echo-1920x1080.png`。

## 2026-11-09 右下角 E 与 Space HUD

- 使用当前工程 `assets/ui/战斗界面/新，右下ui` 中已纳入版本的 E1–E5 和 S1–S5。用户提供的另一台机器绝对路径在本机不存在。`scripts/ui/game_ui.gd` 在运行时以 `AtlasTexture` 取原图有效区域，按原图间距锚定右下角，道具图标和文字在各自圆槽内显示。
- Space 槽读取现有冲撞冷却进度。E 槽空手用 E1、持有用 E5，使用准备期间读取 `scripts/game/match.gd` 随 HUD 状态发送的准备进度。五帧在进度 0%、25%、50%、75%、100% 时依次显示。
- 在 `E:\desktop\codex\.tmp\ColGame-action-hud-20261109\project` 用 Godot 4.7.2 非无头运行 `res://tests/presentation_probe.tscn`、`res://tests/props_probe.tscn` 和 `res://tests/spectator_probe.tscn`，三项通过。临时 `res://tests/action_hud_runtime_probe.tscn` 通过正式离线入口验证按 E 准备和消耗道具，以及按 Space 后完整冷却。四种窗口尺寸的 HUD 布局和两组全部帧均已核对，截图位于 `E:\codex\生成图像_按批次归档\20261109_175139_HEY_BUMP右下角HUD\images`。

## 2026-11-09 怪物舒缓近身攻击

- `scenes/ai/monster_tree.tscn` 在追查限制前运行舒缓近身攻击。开局前 4 秒及之后的舒缓期间，怪物会对 1.5 米内同层无遮挡的玩家原地锁向预警和攻击。近身出手独立于短追查预算、停追与停听，仍遵守攻击错峰和恢复空档。联机 AI 标识为 `ai-1.6-calm-defence`。
- 用 Godot 4.7.2 在 `E:\desktop\codex\.tmp\ColGame-calm-defence-20261109\project` 执行 `tools/test-gameplay.ps1 -Godot <控制台程序> -Probes monster_calm_runtime_probe,wander_probe`。临时怪物探针 49 项断言通过，覆盖距离、高台、命中、恢复空档、卸压和舒缓交界、快照重放。游走探针 105 项通过。用 `tools/test-app.ps1 -Godot <控制台程序> -Players 2 -AI 2` 完成本机双端两局，最终位置误差 0 像素。全量 `ai_probe` 的陪练转速和盲冲概率断言在改动前的 `baseline` 副本同样失败。

## 2026-11-09 摄像头取景器观战界面

- `scripts/ui/spectator_viewfinder.gd` 使用封面的焦棕、橘红、纸黄配色绘制四角取景框、指示灯和对焦标记。顶部快捷键仍是 `Shift+Tab` 和 `Tab`。`scripts/ui/game_ui.gd` 按当前机位更新取景器。
- `shaders/spectator_switch.gdshader` 在观战机位切换时播放约 0.24 秒压暗、扫描线和分段横向错位。相同机位的状态刷新沿用现有转场。切换期间机位和鼠标补给定位使用即时更新后的实际画面坐标。
- 用 Godot 4.7.2 在 `E:\desktop\codex\.tmp\ColGame-camera-ui-20261109\project` 非无头运行 `res://tests/spectator_probe.tscn` 和 `res://tests/presentation_probe.tscn`，两项通过。已查看稳定画面和转场截图，位于 `E:\codex\生成图像_按批次归档\20261109_140301_HEY_BUMP摄像头观战\images`。同期补上 `scripts/game/match.gd` 中 `player_state` 的字典类型，解决陪练 AI 工作区改动导致的 Godot 解析错误。

## 2026-11-09 观战顶部快捷键

- `scripts/ui/game_ui.gd` 将带固定文案的观战横幅改为左右箭头和 Godot 标签，左侧显示 `Shift+Tab`，右侧显示 `Tab`。共用 `assets/ui/观战/切换机位箭头.svg` 并镜像右箭头，移除中央标题牌。底部机位与空投状态独立显示。
- 用 Godot 4.7.2 在 `E:\desktop\codex\.tmp\ColGame-spectator-shortcuts-20261109\project` 执行 `--headless --path <副本路径> --import`，再非无头运行 `res://tests/spectator_probe.tscn` 和 `res://tests/presentation_probe.tscn`，均通过。观战探针验证两个标签和实际 Tab 键切换，截图在 `E:\codex\生成图像_按批次归档\20261109_135621_HEY_BUMP观战快捷键核查\images\spectator-camera.png`。

## 2026-11-09 移除战斗头像

- `scripts/ui/game_ui.gd` 移除战斗 HUD 左下角头像及底框的显示节点。房间、角色选择与结算页继续使用各自头像。
- 用 Godot 4.7.2 在 `E:\desktop\codex\.tmp\ColGame-remove-hud-portrait-20261109\project` 非无头运行 `res://tests/presentation_probe.tscn` 和 `res://tests/spectator_probe.tscn`，两个探针通过。仅在副本中将截图路径重定向到 `E:\codex\生成图像_按批次归档\20261109_135155_HEY_BUMP战斗头像核查\images`，并查看 `echo-1920x1080.png` 确认左下角头像和底框已消失，操作提示正常显示。

## 2026-11-09 单一胜者结算

- 正式对局取消时限结算。第 164 秒到达 8 米圈后继续比赛，HUD 显示已用时。房主在同一模拟帧的淘汰事件全部确认后结算，最后仍有命数的参赛者获胜。若最后几人同时耗尽命数，则比较这批参赛者的本局淘汰数，同分由本局种子、局号和帧号确定唯一胜者。
- `scripts/game/match.gd` 的结果增加 `winner_id`，保留实际存活者与淘汰记录。结算页按胜者 ID 显示名称和高亮。联机会话增加 `winner-1` 标识。 Windows 导出包随附的 `docs/windows-readme.txt` 已同步最终圈、圈外扣命与决胜规则。多人联机与离线综合测试使用各自的测试收尾，正式规则使用真实淘汰事件结束。
- 在 `E:\desktop\codex\.tmp\ColGame-single-winner-20261109\project` 用 Godot 4.7.2 运行 `tools/test-gameplay.ps1 -Godot <控制台程序> -Probes rules_probe,lives_probe,winner_runtime_probe`、`tools/test-solo.ps1 -Godot <控制台程序>` 和 `tools/test-app.ps1 -Godot <控制台程序> -Players 2`。规则、复活、4／8 人离线均通过。双人联机两局均由唯一存活者获胜。加 `-AI 2` 再跑两局，两端结果一致。临时胜者探针确认 181 秒继续比赛、同帧全灭按淘汰数决胜、同分可复现以及结果页显示胜者。
- 连续长局验证在 `E:\desktop\codex\.tmp\ColGame-overtime-playthrough-20261109\project` 以 Godot 4.7.2 运行 `--headless --path <副本路径> res://tests/overtime_playthrough.tscn`。正式离线入口使用手工场地 01，以静止陪练及关闭怪物与陷阱隔离缩圈。模拟时钟连续推进，第 164、180、181 秒均有两人存活、半径 8 米，随后按方向键出圈。连续 5 秒圈外后在第 186.58 秒结算，结果页显示唯一存活的陪练。工作目录的 `overtime_playthrough.log` 以 `OVERTIME PASS` 结束。

## 2026-11-09 缩圈跟随怪物卸压

- `scripts/game/game_rules.gd` 复用 `AIRhythm.sample`。安全区从 25.5 米开始，前五次卸压分别在第 32–36、64–68、96–100、128–132、160–164 秒线性收缩，每次减 3.5 米，之后维持 8 米。高压和舒缓期间半径固定。缩圈独立于房间的怪物开关，并使用可达地图中心。联机会话增加 `zone-2` 标识。
- 圈外连续 300 tick（5 秒）扣一命，回圈清零。阶段提示随卸压同步计算，战斗 HUD 显示圈外倒计时。8 米的最终圈可继续容纳玩家和复活点。
- 使用 Godot 4.7.2 在 `E:\desktop\codex\.tmp\ColGame-zone-rhythm-20261109\project` 运行 `tools/test-gameplay.ps1 -Godot <控制台程序> -Probes rules_probe,ai_probe,wander_probe,lives_probe,map_probe,zone_runtime_probe`。各探针通过，临时缩圈探针 191 项断言覆盖缩圈越线、回圈、边界、高地和默认 5 秒倒计时。另运行 `tools/test-app.ps1 -Godot <控制台程序> -Players 2 -AI 2`，两局结果一致。全量 `gameplay_probe` 仍触发既有撞墙断言，改动前日志可见 `E:\desktop\codex\.tmp\ColGame-lives-baseline-20261109\project\build\gameplay_probe.log`。

## 2026-11-09 地图怪物节奏

- `scripts/ai/ai_rhythm.gd` 保留开局 8 秒舒缓，之后按高压 24 秒、卸压 4 秒、舒缓 4 秒循环。开局舒缓前 4 秒关闭主动追查，开局后半段与每轮舒缓允许短追查。舒缓近身攻击见上节。HUD 倒计时和陪练的高压战术共享公共节奏。联机版本的 AI 标识改为 `ai-1.5-monster-rhythm`。
- 使用 Godot 4.7.2 在 `E:\desktop\codex\.tmp\ColGame-monster-rhythm-20261109\project` 运行 `tools/test-gameplay.ps1 -Godot <控制台程序> -Probes ai_probe,wander_probe`。AI 专项 175 项、游走专项 105 项通过，覆盖阶段边界、循环编号、HUD 倒计时、卸压关停和舒缓短追查。随后运行 `tools/test-app.ps1 -Godot <控制台程序> -Players 2 -AI 2`，本机双端加两名陪练完成两局，结果一致，最终位置误差 0 像素。

## 2026-11-09 陪练近身交战曲线

- 正式配置 `resources/ai/default_bot_profile.tres` 从开局计时。前 30 秒为 15%，30–90 秒平滑升至 70%，90–120 秒保持 70%，120–150 秒平滑升至 80%，之后保持 80%。`scripts/game/simple_ai.gd` 用原有 smoothstep 实现两段过渡。`BotProfile` 支持调节中段时间和概率，未设置有效中段时间的旧配置沿用单段平滑曲线。
- 使用 Godot 4.7.2 在 `E:\desktop\codex\.tmp\ColGame-conflict-curve-20261109\project` 执行 `tools/test-gameplay.ps1 -Godot <控制台程序> -Probes ai_probe` 和 `tools/test-solo.ps1 -Godot <控制台程序>`。AI 专项 162 项断言通过，涵盖五段曲线、相同起止概率和脱战；4／8 人离线回归通过。日志位于该副本的 `build` 目录。

## 2026-11-09 开局随机分配出生点

- `scripts/main.gd` 把已同步的 `Session.round_seed` 传给 `ColGameMatch.build`。`scripts/game/match.gd` 使用种子和局号打乱地图已有的 8 个出生点索引，按参赛槽位无放回分配给真人与陪练 AI。地图坐标、布局指纹和倒地后的安全区复活逻辑不受影响。未传种子的内部测试构建继续采用原地图顺序。联机版本号更新到 `colgame-21`，防止不同开局逻辑的客户端混用。
- 在 `E:\desktop\codex\.tmp\ColGame-shuffled-spawns-20261109\project` 用 Godot 4.7.2 运行 `--headless --path <副本路径> res://shuffled_spawns_probe.tscn`。正式离线开局路径验证了 4 人和 8 人分配、点位不重复、全部来自原地图、固定种子与局号时可复现，以及更换局号后可以得到不同分配。`lives_probe` 和 `map_library_probe` 也通过。未运行联机测试。

## 2026-11-09 初始出生点核查

- 「手工场地 01」源文件 `resources/maps/prebuilt/manual-01.json` 手工配置 4 个角落出生点。`scripts/map/map_generate_reader.gd` 从连通地面补至 8 个。倒地后的多命复活走安全区选点逻辑。
- 在 `E:\desktop\codex\.tmp\ColGame-spawn-audit-20261109\project` 使用 Godot 4.7.2 运行 `--headless --path <副本路径> res://spawn_audit.tscn`，通过正式地图生成器核对 8 个点互不重复且均在连通区域。坐标见同级工作目录的 `spawn_audit.log`。

## 2026-11-09 敌人 AI 计时核查

- 核对编辑器当前打开的工程。`project.godot` 使用 60 tick／秒，正式对局的结束条件见「单一胜者结算」。`scripts/ai/ai_rhythm.gd` 定义怪物公共节奏，现行参数见「地图怪物节奏」。
- 怪物预算见 `scripts/ai/monster_strategy.gd` 和 `scripts/ai/leaves/monster_*.gd`。舒缓、高压大圈、高压小圈的调查／搜索（含最后 1 秒停听）／总预算分别为 2／1／3、12／4／16、6／2／8 秒。用尽后停追至少 3 秒。攻击链为 0.8 秒预警、0.2 秒攻击、0.8 秒恢复，再留 1 秒预警空档。半径 6 米起用小圈规则，2 米起停止发起新追查或攻击。现行安全区最小 8 米，常规对局沿用高压大圈规则。
- 陪练计时以 `scripts/ai/bot_profile.gd` 与 `resources/default_rules.tres` 为准。默认标准档每 0.1 秒决策，感知延迟 0.2–0.4 秒。近身交战概率已更新，现行参数见「陪练近身交战曲线」。默认主动脱离 2 秒，再对同目标保留 3 秒间隔。真人和陪练共用 0.5 秒蓄力、最多 20 tick 冲撞、冲撞结束后 3 秒冷却。
- 复核在本项目根目录执行 `rg -n 'CALM|PRESSURE|RELEASE|investigate|search|total' scripts/ai/ai_rhythm.gd scripts/ai/monster_strategy.gd`，并查看 `scripts/ai/bot_profile.gd` 和 `resources/default_rules.tres`。本次结论来自源码及实际加载资源，未运行对局，未修改游戏逻辑。

## 2026-11-09 战斗 HUD 第三格

- `scripts/ui/game_ui.gd` 移除顶部第三格的安全区状态文字，并把状态栏贴图裁切至源图宽 488 像素，边框在倒计时格右侧结束。圈外倒计时和等待复活提示位于状态栏下方。`tests/presentation_probe.gd` 检查缩短后的边框范围。
- 在 `E:\desktop\codex\.tmp\ColGame-hud-zone-text-20261109\project` 使用 Godot 4.7.2 运行 `--headless --path <副本路径> res://hud_crop_probe.tscn`，日志以 `HUD CROP PASS` 验证边框宽 244 个界面单位，完整包住存活人数、命数和倒计时。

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

## 2026-11-09 单机陪练接收玩家坐标

- 从正式开局起，第 30、60 秒各发令一次，第 75 秒起每 15 秒发令一次。每次在确认的对局帧读取真人位置和在场状态。从同一帧仍在场的陪练中按对局种子随机抽一名，只向它提交坐标。真人倒地或无在场陪练时跳过当次发令。
- `scripts/game/match.gd` 负责单机发令，`scripts/game/simple_ai.gd` 和 `scripts/ai/leaves/visit_player_position.gd` 在 `scenes/ai/bot_tree.tscn` 中接入移动与攀爬。陪练先处理已开始的动作、避险和回圈，再前往采样坐标。抵达附近、倒地或 30 秒有效期结束后恢复通常行为。
- 在 `E:\desktop\codex\.tmp\ColGame-solo-player-position-20261109\project` 使用 `E:\godot\Godot_v4.7.2-stable_win64_console.exe`。运行 `tools/test-solo.ps1 -Godot <控制台程序>` 和 `tools/test-gameplay.ps1 -Godot <控制台程序> -Probes ai_probe,platform_probe,lives_probe`，均通过。
- 使用同一控制台程序运行 `--headless --path <副本路径> res://tests/position_visit_probe.tscn`，验证正式单机流程第 30、60 秒各发一次，首个陪练绕过真实地图障碍抵达玩家移动前的位置。加 `-- --lan` 验证局域网房间第 30 秒没有发令。另运行 `res://tests/position_visit_platform_probe.tscn` 验证指令驱动上下台。日志位于副本上一级，成功标记分别是 `POSITION VISIT PASS`、`LAN POSITION PASS` 和 `POSITION PLATFORM PASS`。
- 15 秒节奏验证使用 `E:\desktop\codex\.tmp\ColGame-solo-player-position-cadence-20261109\project`。从该副本运行控制台程序 `--headless --path <副本路径> res://tests/position_cadence_probe.tscn`，日志 `position_cadence.log` 以 `CADENCE PASS` 确认第 30、60、75、90 秒各发令一次，且指令有效期为 30 秒。同一副本的 4／8 人单机回归通过。
