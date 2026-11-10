# 场景音频

`menu.ogg`、`battle.ogg`、`victory.ogg`、`defeat.ogg` 来自用户提供的 `defeat sound` 文件夹。原文件保持不变，处理后的资源使用 44.1 kHz 双声道 Ogg Vorbis。用途以本表为准，原始文件名保留下载时的标注。

| 用途 | 原始文件 | 处理 |
| --- | --- | --- |
| 主界面、设置、房间 | `grand_project-funky_30sec-局内.mp3` | 取 7.705～23.065 秒，保留 8 个小节；末尾 60 ms 与起点前的音频交叉混合 |
| 对局、死亡观战 | `darren_hirst-magic-forest-局外.mp3` | 取 9.025～99.025 秒，保留 40 个小节；末尾 120 ms 与起点前的音频交叉混合 |
| 本地玩家获胜 | `victory sound.mp3` | 去除静音填充，保留衰减尾音，处理端点 |
| 本地玩家失败 | `defeat sound.mp3` | 同上 |
| 按钮选择 | Kenney Interface Sounds 1.0 的 `Audio/click_003.ogg` | 保留短点击，去除填充，峰值调整至约 −20 dBFS |

循环不缩短小节长度，也不在播放完成后手动重启。Godot 的 Ogg 循环播放直接跨越处理过的边界，避免重启播放器造成空隙。背景音乐切换使用 1 秒交叉淡化；结算时背景在 0.35 秒内淡出，胜负音效结束后再淡入局外音乐。离开结算时，未播完的胜负音效在 0.18 秒内淡出。

胜负按房间快照中的本地玩家 ID 判断。淘汰后继续播放局内音乐，最终结算才播放胜负音效。重复结算消息、结算翻页和房间刷新不会重播。按钮音效覆盖鼠标、键盘和开关按钮的有效按下操作；悬停、自动获得焦点和刷新界面不发声，60 ms 内的重复触发合并。

## 固定混音

两首音乐和胜负音效归一化到约 −23 LUFS，编码后偏差小于 0.3 LU。运行时分配如下，不增加游戏内音量设置：

| 声部 | 额外增益 | 播放响度／用途 |
| --- | --- | --- |
| 局外音乐 | −4 dB | 约 −27 LUFS |
| 局内音乐 | −10 dB | 约 −33 LUFS，为脚步和碰撞留出空间 |
| 胜利／失败 | 0 dB | 约 −23 LUFS，两者响度一致 |
| 按钮 | 0 dB | 约 −20 dBFS 峰值；短音不使用不适用的整合响度指标 |
| 既有玩法提示与撞击 | 保留各事件原有增益 | 单独送入 Gameplay 总线，保留距离衰减和撞击强弱 |

`default_bus_layout.tres` 为所有声部提供统一的 −1 dBFS 主输出限幅。固定音乐增益在 `scripts/presentation/scene_audio.gd` 中调整，原始碰撞强度参数仍由玩法规则控制。音频管理器只在客户端创建，不影响服务器状态、声波传播或 AI 听觉。

## 来源与复现

按钮音效来自 [Kenney Interface Sounds](https://kenney.nl/assets/interface-sounds)，许可为 CC0，原始许可保存在 `Kenney-License.txt`。2026-11-10 下载包 `kenney_interface-sounds.zip` 的 SHA-256 为 `f2193d072726d6758a5f7871b2dcc54dcce0d5c35c6f0a62f92549b327c81232`。四个用户提供的音频不适用 Kenney 的许可。

`processing.json` 记录每个源文件的 SHA-256、循环区间、编码后响度、峰值和接缝采样差。安装 Python、NumPy 和 FFmpeg 后可重新生成：

```powershell
python tools/prepare_scene_audio.py --source 'C:\Users\11025\Downloads\defeat sound' --kenney build/audio-source/kenney-interface
```

`tools/test-presentation.ps1` 包含 `scene_audio_probe`，覆盖循环边界、快速切换、观战、远端玩家胜负判定、结算去重、键盘按钮、禁用按钮和多路撞击混音。实际输出保存为 `build/scene-audio.wav`；`tools/check-scene-audio.py` 检查成品响度、接缝和录制输出峰值。
