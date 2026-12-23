# 调研记录与选型依据

目标：做一个放进仓库就能用、能“按方向选择工具”的 Windows 开发环境准备方案。

## 可选方案对比

| 方案 | 做法 | 优点 | 局限 | 是否采用 |
|---|---|---|---|---|
| **自写 PowerShell + 文本 profile** | `profiles/*.txt` 列包，`install.ps1` 调 winget / scoop | 零依赖、清单可读可改、可 `-DryRun`、可进 Git | 要自己维护 ID | ✅ 本仓库核心 |
| ChrisTitusTech/winutil | 管理员 PowerShell 运行 `irm "https://christitus.com/win" \| iex`，图形界面 Install 页按类别勾选；Tweaks 页做系统优化；支持 preset JSON 复用 | 交互式勾选、覆盖广 | 要管理员权限；Tweaks 有不可逆项（如移除 Edge）；不适合做逐项目声明 | 作为可选入口写进 README |
| WinGet 原生声明式配置 | `winget configure -f xxx.winget`（DSC YAML） | 微软官方、可复现 | YAML 写法门槛高、2026 年仍是新特性，维护成本高于文本清单 | 未采用，README 提及 |
| Scoop | 便携 CLI 工具，main/extras bucket，无 UAC 污染 | 适合 ripgrep/openocd 这类 CLI | GUI 大型软件覆盖不如 winget；不能管理员运行 | ✅ 处理 `scoop` 行 |
| devbox / mise / Dev Containers | `devbox.json` / `.mise.toml` / `devcontainer.json` 声明环境 | 项目级可复现，适合多语言运行时版本 | 引入 Nix 或容器依赖，对“装机总清单”偏重 | 未采用，列为后续扩展 |

## 关键事实与来源

- **WinGet 精确安装**：`winget install --id <ID> --exact --source winget`，可加 `--accept-source-agreements --accept-package-agreements --disable-interactivity`。
  - 来源：<https://learn.microsoft.com/zh-cn/windows/package-manager/winget/configure>（configure 子命令）、<https://thedroidguy.com/how-use-winget-install-apps-in-windows-11-1298496>（`--id ... -e` 示例）
- **已核对的 winget ID**：
  - `Git.Git`、`Microsoft.PowerShell`、`Microsoft.PowerToys` 等常见 ID（winget 社区标准示例）
  - `Google.PlatformTools`（Android SDK Platform-Tools，当前 37.0.4）：<https://winpkg.com/apps/Google.PlatformTools>
  - `Arm.GnuArmEmbeddedToolchain`（版本 14.2.Rel1）：<https://wingetly.io/apps/arm/gnu-arm-embedded-toolchain>
  - `SoftwareFreedomConservancy.QEMU`（11.1.0）：<https://winpkg.com/apps/SoftwareFreedomConservancy.QEMU>
  - `Genymobile.scrcpy`：<https://blog.csdn.net/weixin_30363285/article/details/170576744>
- **Scoop 包**：`openocd` 在 main bucket（`scoop install main/openocd`）；`extras` bucket 可用 `scoop bucket add extras`；
  - 来源：<https://pkg.so/brew/open-ocd/>、<https://zauberer.hatenablog.com/entry/2022/10/31/061958>
  - `gcc-arm-none-eabi`、`openocd`、`cmake`、`ninja` 也可用 scoop 安装（STM32-CMake 实践）：<https://duanyll.com/2024/3/1/STM32-CMake/> —— 本仓库为去重，CMake/Ninja/Arm 工具链走 winget，仅 `openocd` 走 scoop。
- **WinUtil**：启动命令 `irm "https://christitus.com/win" | iex`（管理员）；官方文档要求 Windows 11；Tweaks 的 Minimal/Advanced 预设不创建还原点，卸载 Edge 不可逆：
  - <https://winutil.christitus.com/guides/getting-started/>
  - <https://gigazine.net/gsc_news/en/20261207-winutil>
- **devbox + mise + Dev Containers** 的定位与配置文件名：<https://www.funailog.com/blog/2026/development-environment-2026/>、<https://1337skills.com/es/cheatsheets/devbox/>
- **Windows 包管理器分工**（winget GUI/常规、Scoop CLI、UniGetUI 图形前端、Nix 类）：<https://yarygintech.com/articles/windows-package-managers/>
- **软件清单仓库** `stackia/best-windows-apps`：<https://m.weibo.cn/detail/5343116892046896>

## 坑点（写脚本时已规避）

1. **不要管理员运行**：Scoop 明确不支持管理员权限安装。
2. **执行策略**：README 统一给 `powershell -ExecutionPolicy Bypass -File .\install.ps1`，避免 `无法加载文件` 报错。
3. **Windows PowerShell 5.1 编码**：默认按 ANSI 读无 BOM 脚本，所以 `install.ps1` 保持纯 ASCII 输出；profile 文件读取时显式 `-Encoding UTF8`，允许写中文注释。
4. **winget“无可用更新”退出码**：`-1978335189`（0x8A15002B）视为已安装/跳过，不当失败。
5. **scoop `bucket/package` 写法**：脚本自动 `scoop bucket add <bucket>`，重复添加忽略错误。
6. **PATH 生效**：装完新开终端；Scoop 自动安装后脚本会把 `%USERPROFILE%\scoop\shims` 临时加回当前进程 PATH。
7. **重复安装**：不同 profile 含同一 ID（如 `CMake.CMake`）时按 `source:id` 去重；`watch` 通过 `include embedded` 继承。
8. **未验证项**：`GodotEngine.Godot` 未在公开 winget ID 查询页抓到（页面 404），按惯例写入，如 `winget search Godot` 显示不同 ID 请改 `profiles/godot.txt`。