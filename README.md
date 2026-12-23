# dev-setup

按需选择、一条命令装好 Windows 开发环境的小仓库：**纯文本 profile 清单 + 一个 PowerShell 脚本**，用 `winget`（GUI/大型软件）和 `Scoop`（便携 CLI 工具）安装。`tools/` 下收录自研工具（`adb-mcp-server` 从原仓库连同 git 历史合并进来）。

## 目录结构

```
dev-setup/
├── install.ps1          # 安装脚本（PowerShell 5.1+ / 7 均可）
├── profiles/            # 按方向分类的软件清单，想改就改
│   ├── common.txt       # 通用基础
│   ├── cpp.txt          # C/C++ 桌面
│   ├── android.txt      # Android 刷机/调试 + Node.js
│   ├── embedded.txt     # 嵌入式/裸机
│   ├── watch.txt        # 手表固件（继承 embedded）
│   ├── godot.txt        # Godot + Blender
│   └── web.txt          # Node / Python
├── tools/
│   └── adb-mcp-server/  # 自研 ADB MCP Server（原 LLL-404/adb-mcp-server，保留完整提交历史）
└── docs/
    └── RESEARCH.md      # 方案调研、选型依据与坑点（带来源）
```

## 快速开始

在**普通（非管理员）PowerShell** 里进入本目录：

```powershell
# 1. 看有哪些 profile、各含什么
powershell -ExecutionPolicy Bypass -File .\install.ps1 -List

# 2. 先预览要执行什么（不安装）
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Profile common,cpp -DryRun

# 3. 正式安装（首次建议加 -InstallScoop，脚本会帮你装 Scoop）
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Profile common,cpp -InstallScoop

# 4. 装全部（自动去重）
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Profile all -InstallScoop

# 只处理某一类包
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Profile common -Only winget -InstallScoop
```

PowerShell 7（`pwsh`）里把 `powershell` 换成 `pwsh` 即可。

> 注意：**不要用管理员窗口跑**，Scoop 拒绝在管理员权限下安装；遇到 `winget` 装 machine 级包（如 QEMU）会弹 UAC 确认，正常点“是”即可。

## Profiles

| Profile | 装什么 | 来源 |
|---|---|---|
| `common` | Git、7-Zip、VS Code、Windows Terminal、PowerShell 7、PowerToys、Everything；ripgrep、fd、fzf、bat、jq、gh | winget + scoop |
| `cpp` | LLVM/Clang、CMake、Ninja | winget |
| `android` | Android Studio、adb/fastboot（Platform-Tools）、scrcpy、Node.js LTS（给 adb-mcp-server 用） | winget |
| `embedded` | Arm GNU 工具链、Python 3.12、Rustup、QEMU、CMake、Ninja、OpenOCD | winget + scoop |
| `watch` | `include embedded`（nRF52 / Zephyr 裸机所需），装完再 `pip install west` | 继承 |
| `godot` | Godot、Blender | winget |
| `web` | Node.js LTS、Python 3.12 | winget |

## tools/adb-mcp-server

通过 MCP 协议用 ADB 控制 Android 设备的自研服务（20 个工具：设备信息、截图、点击/滑动/输入、应用管理、Shell、文件拉取、UI 树定位点击）。

- 运行环境：Node ≥ 18（已包含在 `android` profile 的 `OpenJS.NodeJS.LTS` 里）+ ADB（`android` profile 的 `Google.PlatformTools`；也可单独跑该目录自带的 `setup-adb.ps1`）
- 构建、运行与 MCP 客户端配置见 `tools/adb-mcp-server/README.md`：

```powershell
cd tools\adb-mcp-server
npm install
npm run build
npm start
```

## 怎么加新工具

编辑 `profiles/*.txt`，一行一个：

```
winget <精确的 winget ID>       # 例：winget Git.Git
scoop  <scoop 包名>             # 例：scoop ripgrep
scoop  extras/<包名>            # 指定 bucket，脚本会自动 scoop bucket add
include 其他profile名           # 继承另一个 profile
```

查 ID：`winget search <关键词>` 或 `scoop search <关键词>`。

## 升级与卸载

```powershell
winget upgrade --all
scoop update *
winget uninstall --id <ID> --exact
scoop uninstall <包名>
```

## 其他“按需选工具”方式（见 docs/RESEARCH.md）

- 想图形界面勾选：`ChrisTitusTech/winutil`（管理员 PowerShell：`irm "https://christitus.com/win" | iex`）
- 想要项目级完全可复现环境：`devbox`（`devbox.json`）、`mise`（`.mise.toml`）、VS Code Dev Containers（`devcontainer.json`）
- 微软官方声明式配置：`winget configure -f xxx.winget`
- 纯清单参考：`stackia/best-windows-apps`、`sindresorhus/awesome`、`DevDocs`