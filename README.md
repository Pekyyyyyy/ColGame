# ColGame

以 GDScript 为主要开发语言的 Godot 项目，使用 Compatibility 渲染器。主场景为 `scenes/main.tscn`，可作为 2D 或 3D 游戏的起点。

本文中的路径和命令均以 `ColGame/` 仓库根目录为基准。

## 环境要求

- 推荐使用 Godot 4.7.2 标准版。
- 已有 Godot 4.7.2 .NET 版时，也可以直接打开和运行项目。

当前项目使用 GDScript，运行和开发无需 .NET SDK。引擎安装位置不影响仓库目录结构。引擎下载见 [Godot 4.7.2 官方发布页](https://github.com/godotengine/godot/releases/tag/4.7.2-stable)。

## 获取并运行项目

首次获取项目时，执行：

```shell
git clone git@git.code.tencent.com:kyPeng/ColGame.git
cd ColGame
```

1. 在 Godot 项目管理器中导入仓库根目录的 `project.godot`。
2. 打开项目后，按 `F5` 运行主场景。初始场景没有游戏内容，运行后显示空白窗口，输出面板显示 `ColGame is ready.`。
3. 按 `F8` 停止运行。

## 脚本开发

使用 Godot 内置脚本编辑器或支持 GDScript 的外部编辑器，从 `scripts/main.gd` 开始编写代码。脚本使用制表符缩进，格式约定见 `.editorconfig`。

脚本由 Godot 加载和执行，无需单独运行 `dotnet build` 或还原 NuGet 包。项目缓存与导入数据由编辑器自动生成，保存在 `.godot/` 中。

### 后续使用 C#

后续可以按需要引入 C#。开发 C# 脚本时，需要使用 Godot .NET 版并安装对应的 .NET SDK，同时将生成的 C# 工程文件纳入版本管理。使用 C# 脚本的场景需要 .NET 版运行。

## 仓库目录

```text
ColGame/                      # 项目和 Git 仓库根目录
├── project.godot             # Godot 项目配置
├── scenes/
│   └── main.tscn             # 主场景
├── scripts/
│   ├── main.gd               # 主场景 GDScript 脚本
│   └── main.gd.uid           # 脚本资源标识
├── .editorconfig             # 编辑器格式约定
├── .gitattributes            # Git 换行符规则
├── .gitignore                # Git 忽略规则
├── README.md
└── .godot/                   # 本地生成的缓存和导入数据，不纳入版本管理
```

## 版本管理范围

版本管理仅覆盖 `ColGame/` 目录内未被忽略的文件。父目录以及仓库外的引擎、下载包、编辑器数据和本机辅助脚本不属于本仓库，项目不依赖固定的父级目录布局。

默认分支为 `main`，远程仓库为 `git@git.code.tencent.com:kyPeng/ColGame.git`。在仓库根目录执行 Git 操作。

场景、脚本、工程配置和 Godot 生成的 `.uid` 文件应一并提交。`.gitignore` 已排除 `.godot/`、本地 IDE 状态、生成的翻译文件和导出产物。`.gitattributes` 统一文本文件的换行符为 LF。

## 导出游戏

在 Godot 中安装与引擎匹配的导出模板，再配置导出目标。可将导出产物保存到仓库根目录下的 `build/` 或 `dist/`；这两个目录已被 Git 忽略。
