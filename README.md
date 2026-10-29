# ColGame

使用 Godot 4.7.2 .NET 版（Windows x64）创建的 C# 项目，使用 Compatibility 渲染器，目标框架为 .NET 8。主场景为 `scenes/main.tscn`，可作为 2D 或 3D 游戏的起点。

## 打开项目

1. 双击工作目录中的 `Open-ColGame.cmd`，打开 Godot 编辑器。
2. 按 `F5` 编译并运行主场景。初始场景没有游戏内容，运行后显示空白窗口，输出面板显示 `ColGame C# project is ready.`。
3. 按 `F8` 停止运行。

也可以在 Godot 项目管理器中导入本目录的 `project.godot`。

从远程仓库克隆后，需自行准备 Godot 4.7.2 .NET 版和 .NET SDK，再导入 `project.godot`。上述启动脚本位于本机工作目录中，不包含在项目仓库内。

## 编辑和编译 C#

使用支持 C# 的编辑器或 IDE 打开 `ColGame.sln`，从 `scripts/Main.cs` 开始编写代码。

本机已有 .NET SDK 9.0.301 和 .NET 8 运行时。首次编译需要还原 Godot NuGet 包；`NuGet.Config` 将包缓存放在 `.godot/nuget/packages/` 中。

在工作目录中运行 `Build-ColGame.cmd` 可单独编译项目。该脚本和编辑器启动脚本会将本次进程使用的 .NET CLI 数据与 NuGet 缓存定位到工作目录。

## 本地目录

```text
Godot/
├── ColGame/                   # 项目和 Git 仓库根目录
├── engines/godot-4.7.2-dotnet/ # .NET 引擎及便携模式的 editor_data
├── downloads/                # 官方安装包和下载校验记录
├── Open-ColGame.cmd           # 编辑器启动入口
└── Build-ColGame.cmd          # C# 编译入口
```

引擎目录中的 `._sc_` 文件启用便携模式，编辑器数据、设置和缓存保存在同目录的 `editor_data/` 中。项目缓存保存在 `ColGame/.godot/` 中。

## 版本控制

默认分支为 `main`，远程仓库为 `git@git.code.tencent.com:kyPeng/ColGame.git`。提交和推送前，工作目录应为 `ColGame`。引擎和下载包位于项目仓库之外。

`.gitignore` 已排除 `.godot/`、生成的翻译文件和本地导出目录。`.gitattributes` 统一文本文件的换行符为 LF。Godot 生成的 `.uid` 文件应随对应资源一并提交。

当前只准备编辑和运行所需的引擎。导出游戏前，需安装与引擎版本一致的 .NET 导出模板。

引擎来源：[Godot 4.7.2 官方发布页](https://github.com/godotengine/godot/releases/tag/4.7.2-stable)。
