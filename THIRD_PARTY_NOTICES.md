# 第三方组件

本项目使用以下组件；版本及下载包 SHA-256 见 `dependencies.lock.json`。

- Godot 4.7.2，MIT。引擎及其内置第三方库的许可信息由 `Engine.get_license_text()`、`Engine.get_copyright_info()` 和 `Engine.get_license_info()` 导出到发行包的 `licenses/GODOT_COPYRIGHT.txt`。
- netfox、netfox.extras、netfox.internals 1.35.3，Copyright 2023 Gálffy Tamás，MIT。原始许可保留在各自的 `addons/*/LICENSE`，发行包另附 `licenses/netfox.txt`。
- Godot Rapier Physics 0.36.0，Copyright (c) 2023 Fabrice Cipolla, Sp3ctralCat and Dragos Daian，MIT。原始许可位于 `addons/godot-rapier2d/LICENSE`，发行包另附 `licenses/godot-rapier2d.txt`。使用官方 Windows x64 单精度预编译扩展；没有改动原生代码。

netfox 源码保持原样。Rapier 的扩展配置仅保留 Windows x64 库路径。项目适配代码位于 `scripts/network/`，不覆盖上游驱动。

上游来源：[Godot](https://github.com/godotengine/godot-builds/releases/tag/4.7.2-stable)、[netfox](https://github.com/foxssake/netfox/releases/tag/v1.35.3)、[Godot Rapier Physics](https://github.com/appsinacup/godot-rapier-physics/releases/tag/v0.36.0)。
