# ColGame

使用 Godot 4.7.2 .NET 版创建的 C# 项目，使用 Compatibility 渲染器，目标框架为 .NET 8。主场景为 `scenes/main.tscn`，可作为 2D 或 3D 游戏的起点。

本文中的路径和命令均以 `ColGame/` 仓库根目录为基准。

## 环境要求

- Godot 4.7.2 .NET 版。
- .NET SDK 8.0 或更高版本。

引擎和 SDK 由开发者自行安装，安装位置不影响仓库目录结构。引擎下载见 [Godot 4.7.2 官方发布页](https://github.com/godotengine/godot/releases/tag/4.7.2-stable)。

## 获取并运行项目

首次获取项目时，执行：

```shell
git clone git@git.code.tencent.com:kyPeng/ColGame.git
cd ColGame
```

1. 在 Godot 项目管理器中导入仓库根目录的 `project.godot`。
2. 打开项目后，按 `F5` 编译并运行主场景。初始场景没有游戏内容，运行后显示空白窗口，输出面板显示 `ColGame C# project is ready.`。
3. 按 `F8` 停止运行。

## 编辑和编译 C#

使用支持 C# 的编辑器或 IDE 打开 `ColGame.sln`，从 `scripts/Main.cs` 开始编写代码。

在仓库根目录执行以下命令，可单独编译项目：

```shell
dotnet build ColGame.sln
```

首次编译需要联网还原 Godot NuGet 包。`NuGet.Config` 将包缓存放在 `.godot/nuget/packages/` 中，构建产物位于 `.godot/mono/` 中。

## 仓库目录

```text
ColGame/                      # 项目和 Git 仓库根目录
├── project.godot             # Godot 项目配置
├── ColGame.csproj            # C# 工程配置
├── ColGame.sln               # C# 解决方案
├── NuGet.Config              # NuGet 包源及包缓存配置
├── scenes/
│   └── main.tscn             # 主场景
├── scripts/
│   ├── Main.cs               # 主场景脚本
│   └── Main.cs.uid           # 脚本资源标识
├── .editorconfig             # 编辑器格式约定
├── .gitattributes            # Git 换行符规则
├── .gitignore                # Git 忽略规则
├── README.md
└── .godot/                   # 本地生成的缓存和构建产物，不纳入版本管理
```

## 版本管理范围

版本管理仅覆盖 `ColGame/` 目录内未被忽略的文件。父目录以及仓库外的引擎、下载包、编辑器数据和本机辅助脚本不属于本仓库，项目不依赖固定的父级目录布局。

默认分支为 `main`，远程仓库为 `git@git.code.tencent.com:kyPeng/ColGame.git`。在仓库根目录执行 Git 操作。

场景、脚本、工程配置和 Godot 生成的 `.uid` 文件应一并提交。`.gitignore` 已排除 `.godot/`、本地 IDE 状态、生成的翻译文件和导出产物。`.gitattributes` 统一文本文件的换行符为 LF。

## 导出游戏

在 Godot 中安装与引擎版本一致的 .NET 导出模板，再配置导出目标。可将导出产物保存到仓库根目录下的 `build/` 或 `dist/`；这两个目录已被 Git 忽略。
