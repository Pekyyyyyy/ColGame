# 第三方组件

本项目使用以下组件；版本及下载包 SHA-256 见 `dependencies.lock.json`。

按钮音效使用 [Kenney Interface Sounds 1.0](https://kenney.nl/assets/interface-sounds) 的 `click_003.ogg`，许可为 CC0。原始许可位于 `assets/audio/Kenney-License.txt`，Windows 导出附带 `licenses/kenney-interface-sounds.txt`。局内、局外和胜负音频由用户提供；来源、处理方式及校验值见 [场景音频说明](assets/audio/README.md)。

碰撞素材使用 [Kenney Impact Sounds 1.0](https://kenney.nl/assets/impact-sounds) 和 [Kenney Particle Pack 1.1](https://kenney.nl/assets/particle-pack)，均为 CC0。8 个音效由原始录音剪辑和混音而成，另使用 2 张粒子贴图。原始许可位于 `assets/feedback/audio/License.txt` 和 `assets/feedback/particles/License.txt`。Windows 导出附带 `licenses/kenney-impact-sounds.txt` 和 `licenses/kenney-particle-pack.txt`。[资源清单与 SHA-256](assets/feedback/README.md)

- Godot 4.7.2，MIT。引擎及其内置第三方库的许可信息由 `Engine.get_license_text()`、`Engine.get_copyright_info()` 和 `Engine.get_license_info()` 导出到发行包的 `licenses/GODOT_COPYRIGHT.txt`。
- Godot State Charts 0.22.5，Copyright (c) 2023 Jan Thomä，MIT。项目使用 GDScript 插件，许可位于 `addons/godot_state_charts/LICENSE`，Windows 导出脚本将其复制到 `licenses/godot-state-charts.txt`。[上游发行版](https://github.com/derkork/godot-statecharts/releases/tag/v0.22.5)
- netfox、netfox.extras、netfox.internals 1.35.3，Copyright 2023 Gálffy Tamás，MIT。原始许可保留在各自的 `addons/*/LICENSE`，发行包另附 `licenses/netfox.txt`。
- Godot Rapier Physics 0.36.0，Copyright (c) 2023 Fabrice Cipolla, Sp3ctralCat and Dragos Daian，MIT。原始许可位于 `addons/godot-rapier2d/LICENSE`，发行包另附 `licenses/godot-rapier2d.txt`。使用官方 Windows x64 单精度预编译扩展；没有改动原生代码。
- Beehave 2.9.3，Copyright (c) 2023 bitbrain，MIT。固定提交为 `773a5f6dd9b3433cdb8735ab35e9043d4cd60674`。许可保留在 `addons/beehave/LICENSE`，发行包另附 `licenses/beehave.txt`。仅在 `debug/debugger_messages.gd` 和 `debug/global_debugger.gd` 增加 `EngineDebugger.is_active()` 条件，在独立／无头运行时跳过调试消息发送及接收器注册，避免运行或退出时报错；其余插件文件保持上游原样。

netfox 源码保持原样。Rapier 的扩展配置仅保留 Windows x64 库路径。项目适配代码位于 `scripts/network/`，不覆盖上游驱动。

上游来源：[Godot](https://github.com/godotengine/godot-builds/releases/tag/4.7.2-stable)、[netfox](https://github.com/foxssake/netfox/releases/tag/v1.35.3)、[Godot Rapier Physics](https://github.com/appsinacup/godot-rapier-physics/releases/tag/v0.36.0)、[Beehave](https://github.com/bitbrain/beehave/releases/tag/v2.9.3)。
