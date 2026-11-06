# 碰撞音效与粒子

8 个碰撞音效使用 Kenney 的 CC0 录音剪辑混合，正撞和角色碰撞另叠加合成低音。2 张透明贴图来自 Kenney Particle Pack。两份原始许可分别保存在 `audio/License.txt` 和 `particles/License.txt`。

| 来源 | 版本 | 项目资源 | 原始文件 |
| --- | --- | --- | --- |
| [Impact Sounds](https://kenney.nl/assets/impact-sounds) | 1.0 | `audio/wall_01.ogg`～`wall_03.ogg` | `impactWood_medium` 和 `footstep_concrete`，各用编号 000～002 |
| Impact Sounds | 1.0 | `audio/body_01.ogg`～`body_03.ogg` | `impactSoft_medium`，编号 000～002 |
| Impact Sounds | 1.0 | `audio/graze_01.ogg`、`graze_02.ogg` | `footstep_concrete` 和 `footstep_carpet`，各用编号 000、001 |
| [Particle Pack](https://kenney.nl/assets/particle-pack) | 1.1，以包内许可为准 | `particles/spark.png` | `PNG (Transparent)/star_06.png` |
| Particle Pack | 1.1 | `particles/dust.png` | `PNG (Transparent)/smoke_03.png` |

音频裁去了起始静音，经过滤波、包络和峰值调整，输出为 44.1 kHz 单声道 Ogg。正面撞墙约 0.24 秒，撞人约 0.23 秒，擦墙约 0.15 秒。运行时根据接触法线与冲撞方向计算强度，低于 0.5 的墙面接触选用擦墙音。

下载日期：2026-11-05。原始 ZIP 包 SHA-256：

- `kenney_impact-sounds.zip`：`029d734af1582474edf3a694d1b0cebc97c1c152f2f39fa34d4c2bafc5de77f8`
- `kenney_particle-pack.zip`：`b631d4b07f7002549fdcf155f01141ad482f79f3440e4e301eed49ce5f1d8958`

## 调参和验证

在 `resources/default_rules.tres` 的「角色表现」分组调整「碰撞音量」「碰撞特效尺寸」和「碰撞镜头震幅」。三个参数独立生效。运行时最多保留 12 组粒子和 6 路碰撞音效；特效只影响本地表现，不改变碰撞、冷却、回声或 AI 感知。

`scripts/presentation/collision_feedback.gd` 负责声音变体、强度映射、可见性和生命周期。`scripts/game/match.gd` 只在冲撞首次接触时记录 `impact` 事件；事件随已有确认通道发送，在 `impact_event` 信号中分发，不进入玩法的 `sound_event` 通道。联机声效等待主机确认，延迟随网络确认时间变化。

`scripts/presentation/impact_burst.gd` 在接触点绘制碎屑、擦痕或星芒，最多持续 0.46 秒。观察角色亲自参与的碰撞可以在暗处看见。其他碰撞的粒子受直接视野、遮挡和场景光照限制。淘汰声波照常传播，若已听到该次撞击，便跳过同一目标、同一时间步的淘汰提示音。

运行 `tools/test-gameplay.ps1 -Probes gameplay_probe` 检查真实碰撞产生的材质、方向和强度；运行 `tools/test-presentation.ps1` 检查去重、遮挡、强弱、预算、关闭参数和清理。后者将两种效果截图保存到 `build/impact-wall.png` 和 `build/impact-body.png`。
