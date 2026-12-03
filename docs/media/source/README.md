# 视频与音效制作源文件

本目录保存从本机 `build/` 整理出的剪辑脚本、录制场景和配音输入。原文件集中保存在工作区根目录的 `archives/2026-12-03/build/`。脚本沿用制作时的逻辑和路径，供继续编辑与复查；本次整理未重新录制或渲染。

## 内容

| 目录 | 用途 | 原位置 |
| --- | --- | --- |
| `bump-trailer/` | 游戏实机宣传片的剪辑与取景场景 | `build/bump-trailer/` |
| `misheard/` | 30 秒短片的剪辑、素材检查、取景场景及 7 段配音 | `build/misheard/` |
| `misheard-feature/` | 完整短片的剪辑、配乐、画面检查、录制场景及 10 段配音 | `build/misheard-feature/` |
| `impact-review/` | 冲撞音效生成脚本、对比场景、FFmpeg 滤镜与字幕 | `build/impact-review/` |
| `build-support/` | 宣传片使用的冲撞与地形录制场景 | `build/`，还原时不保留 `build-support` 这一层 |
| `asset-downloads/impact/` | 制作脚本实际引用的 20 个 Kenney 音效输入及原许可文件 | `build/asset-downloads/impact/` |

`.gdignore` 阻止 Godot 扫描本目录内的历史场景和脚本，避免与正式项目重复导入。现有成片位于上一级 `docs/media/`。

## 恢复制作环境

1. 将需要使用的目录复制回表中对应的 `build/` 路径。脚本和场景内仍引用 `res://build/...`，Python 脚本也依赖原来的目录层级。
2. 准备项目使用的 Godot 版本、Python、FFmpeg，以及 `numpy`、`Pillow`、`scipy` 和 `opencv-python`。脚本使用 Windows 的微软雅黑等字体；替换字体可能改变文字布局。
3. 将 Python 脚本中的 FFmpeg 绝对路径改为本机程序路径。`impact-review/mix.py` 从 PATH 调用 `ffmpeg`。
4. 下载 [实机录像归档包](https://github.com/Pekyyyyyy/ColGame/releases/download/workspace-2026-12-03/ColGame-media-recordings-2026-12-03.zip)，解压到仓库根目录。压缩包保留 `build/` 相对路径。正式美术、音乐及音效继续从仓库的 `assets/` 读取。

| 录制输入 | 使用方 | 恢复方式 |
| --- | --- | --- |
| `build/bump-trailer/match.avi`、`live.avi` | `bump-trailer/edit.py`、`misheard/edit.py` | 从实机录像归档包还原 |
| `build/misheard/tracking.avi` | `misheard/edit.py` | 从实机录像归档包还原 |
| `build/launch-comparison.avi` | `bump-trailer/edit.py` | 从实机录像归档包还原；`build-support/` 保留录制脚本和场景 |
| `build/terrain-preview.avi` | `bump-trailer/edit.py` | 从实机录像归档包还原；`build-support/` 保留录制脚本和场景 |
| `build/monster-animation.mp4` | `bump-trailer/edit.py` | 从实机录像归档包还原；项目中的 `tests/monster_animation_probe.tscn` 保留怪物动画探针 |
| `build/misheard-feature/<镜头名>/*.jpg` | `misheard-feature/cut.py`、`check.py` | 逐帧图像留在本地；`capture.gd/.tscn` 保留截图逻辑 |
| `build/impact-review/before.avi`、`after.avi` | `compare.filter` | 从实机录像归档包还原；`fixture.gd/.tscn` 保留场景逻辑 |

`mix.wav`、`soundtrack.wav`、`picture.mp4`、预览拼图和日志是制作过程的输出，未复制到本目录。配音输入保留原始 WAV。`misheard-feature/sound.py` 会复用 `misheard/` 中的部分配音，恢复时需要同时保留两个目录。

这些文件记录既有制作过程，尚未验证在当前代码和其他机器上能直接复现相同画面。重新录制可能受游戏代码、资源和时序变化影响；需要逐帧复现旧成片时，应保留本机源片及逐帧图像。

## 素材许可

`asset-downloads/impact/Audio/` 的音效来自 Kenney Impact Sounds，原许可见 [License.txt](asset-downloads/impact/License.txt)。游戏内的其他素材和音乐来源见仓库根目录的 [THIRD_PARTY_NOTICES.md](../../../THIRD_PARTY_NOTICES.md)。本次整理没有为项目创作内容新增许可。
