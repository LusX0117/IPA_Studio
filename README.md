# IPA Studio

**中文** ｜ [English](README_EN.md)

本仓库是 [kda2495/IPA_Downloader](https://github.com/kda2495/IPA_Downloader) 的 fork（二次开发）。

> 上游 README：[Русский](https://github.com/kda2495/IPA_Downloader/blob/main/README.md) ｜ [English](https://github.com/kda2495/IPA_Downloader/blob/main/README_EN.md)
> 本页说明本仓库新增的桌面应用；PowerShell 脚本的完整文档请看上游 README。

> **⚠️ 声明：本项目仅供娱乐与学习使用。**
>
> - 代码**全部由 AI 生成**，主要使用 **Hy4Flash**、**MiniMax M4** 与 **Space Bunny**，没有经过系统的人工代码审查。
> - 项目不提供任何形式的可用性、稳定性或安全性保证，请勿用于商业或生产环境。
> - 请自行承担使用风险；下载、分发 App 的行为需遵守 Apple 的服务条款及当地法律法规。
> - 请仅用自己拥有或有权访问的 Apple 账号操作，不要用他人的账号或购买凭证。

仓库提供两个桌面应用，均复用内置的 `ipatool-cpp` 下载引擎：

- **Flutter 版**（`FlutterApp/`）：仅 **Windows**，支持浅色 / 深色 / 跟随系统主题。
- **SwiftUI 原生版**（`IPAStudio/`）：仅 **macOS**，采用 AppKit 原生窗口。

两者使用同一套视觉语言：渐变品牌标识、卡片化信息分区、状态标签、独立进度卡和两阶段登录弹窗。原有的 PowerShell 脚本、启动器和内置二进制均保持可用。

## 功能

- **有线安装**：下载管理页和本地 IPA 页都可「安装到手机」，自动扫描已连接设备（显示设备名 + 型号 + UDID 尾号），通过 `ideviceinstaller` 经 USB / Wi-Fi 安装 IPA；安装串行排队、显示加载圈与设备名称；下载完成后可自动安装到已连接手机（优先 USB，可在设置关闭）。下载管理分为「下载中 / 已下载 / 安装中 / 安装完成」四页，不再弹出下载完成窗口。
- **下载失败换账号**：遇到未购买、地区不可用或授权失败时，会弹出账号选择，可改用其他已保存账号重新下载
- **设备与更新检查**：连接 iPhone 后自动读取已安装应用及版本号，按设备 UDID 分别保存快照；点「检查更新」按账号区服逐个比对 App Store 最新版本，发现更新后列出清单，勾选后以命中账号下载
- **多账号管理**：可添加多个 Apple ID，一键切换；每个账号的登录状态独立存放，切换账号即切换 App Store 区服（参考 Asspp 的多区服思路，通过为每个账号分配独立 HOME 目录实现）
- Apple 账号登录；只有在账号需要双重认证时才弹出验证码输入框
- 登录成功后自动识别账号所属区服（US / JP / CN 等）并绑定到该账号
- 口令按账号存入本机凭据存储；删除账号时一并清除
- 搜索 App Store 应用，或直接输入 App Store 链接 / App ID（多个用逗号分隔）
- 查看应用历史版本（版本号、最低 iOS、发布日期），可下载指定版本或最新版
- **下载管理**：独立的「下载管理」页面，支持同时下载多个 IPA（并发数 1-5 可设置），超出上限自动排队；带实时百分比进度与速度显示，可取消、失败重试、移除记录和清空已完成
- 下载完成后自动读取 IPA 元数据并按规则重命名，弹出完成提示
- 本地 IPA 管理：Windows 支持打开文件 / 复制路径 / 在资源管理器中定位；macOS 支持 AirDrop 与系统分享、在 Finder 中定位；两端均可删除
- 浅色 / 深色 / 跟随系统三种主题（Windows 版），macOS 跟随系统外观
- 系统代理自动透传，运行日志可复制
- 下载队列在入队时快照账号，中途切换账号不会影响已排队任务
- Windows 产出便携压缩包；macOS 产出 SwiftUI 原生版 DMG

## 目录结构

```
FlutterApp/                    Flutter Windows 桌面应用
  lib/
    models/                   数据模型
    services/                 ipatool 封装、进程执行、IPA 读取、凭据、代理、平台操作
    state/                    全局状态与下载队列
    theme/                    统一主题与配色
    views/                    界面组件
  scripts/                    Windows 资源准备、图标安装与构建脚本
  lib/services/device_client.dart   设备与已装应用读取（libimobiledevice）
  lib/services/update_checker.dart  跨账号轮询更新检查
  assets/AppsList.txt         本地应用清单（构建时从 Files/ 复制）
  assets/engine/windows/      构建时复制的 Windows 引擎与依赖库（不入库）
  assets/icon/                应用图标（Windows ICO）
IPAStudio/                     SwiftUI 原生版（macOS，参与发布）
  Sources/IPAStudio/Views/Design/   macOS 端设计组件
IPA_Downloader.ps1             上游 PowerShell 脚本（未改动）
MainApp/                       内置二进制（ipatool-cpp、libimobiledevice 等，未改动）
Start_IPA_Downloader_*.{sh,bat,command}   上游启动器（未改动）
Files/AppsList.txt             本地应用清单
```

## 本地构建

### Windows（Flutter）

需要 Flutter SDK（Dart 3.4+）与 Windows 10+。构建脚本会从 `MainApp/windows_amd64/` 复制 ipatool 与依赖库到 `FlutterApp/assets/engine/windows/`，并在原生目录缺失时执行 `flutter create --platforms=windows` 生成 Runner 工程。

```powershell
$env:VERSION = "5.7.0"
.\FlutterApp\scripts\build_windows.ps1
```

产物为仓库根目录下的 `IPA-Studio-Windows-x64.zip`。

### macOS（SwiftUI 原生）

需要 macOS 13+ 与 Xcode。

```bash
SWIFT_BUILD_FLAGS=--disable-sandbox ./IPAStudio/build_app.sh
./IPAStudio/make_dmg.sh 5.7.0
mv IPA-Studio-5.7.0.dmg IPA-Studio-Native-5.7.0.dmg
```

调试时若想使用仓库外的引擎，可设置环境变量 `IPATOOL_PATH`。

## 自动构建与发布

仓库内置 GitHub Actions 工作流 `.github/workflows/release.yml`，推送版本标签后会并行构建两个产物：Flutter Windows 压缩包、SwiftUI 原生版 macOS DMG，汇总发布到同一个 Release。

**发布方式一：推送标签（推荐）**

```bash
git tag v5.7.0
git push origin v5.7.0
```

标签支持 `v5.7.0` 或 `5.7.0` 两种写法。推送后自动触发，Release 中包含：

- `IPA-Studio-Native-5.7.0.dmg`（SwiftUI 原生版，macOS）
- `IPA-Studio-Windows-x64.zip`（Flutter 版，Windows）

**发布方式二：手动触发**

在仓库 Actions 页面选择 Release 工作流，填入版本号后运行。产物会发布为**草稿 Release**，确认后再手动发布。

如果同名 Release 已存在，工作流会覆盖更新其中的附件，不会因为重复运行而失败。

## 使用 PowerShell 脚本

原脚本用法见上游 README。

```bash
./Start_IPA_Downloader_macOS.command
```

## 已知限制

- Flutter 版只面向 Windows；macOS 请使用 `IPAStudio` 原生版。
- macOS DMG 为 Apple Silicon（arm64）版本；Windows 压缩包为 x64 版本。
- 应用均为 ad-hoc 签名 / 未签名，分发给其他用户需自行完成代码签名；Windows 版可能触发 SmartScreen 提示。
- 下载进度由 ipatool 的进度输出驱动；历史版本的进度可能不如最新版精确。
- 账号凭据由 ipatool 以机器绑定方式加密存放，**无法跨机器迁移**，换机需重新登录；同一台机器上的多账号切换无需重复登录。

## 开发说明

- 这是**一个娱乐性质的项目**，目的只是验证「让 AI 从零写一个跨平台桌面应用」能做到什么程度。
- 仓库中的 Flutter 版、SwiftUI 原生版、界面设计、构建脚本与 GitHub Actions 工作流，**均由 AI 生成**。
- 主要使用的模型：**Hy4Flash**、**MiniMax M4**、**Space Bunny**。
- 由于没有人工逐行审查，代码风格、错误处理、边界条件都可能存在明显缺陷。发现问题欢迎提 Issue，但不保证修复。
- 不建议把这个项目当作工程实践参考，也不建议在其基础上做严肃的二次开发。

## 授权

MIT，见 [LICENSE](LICENSE)。

本项目是 [kda2495/IPA_Downloader](https://github.com/kda2495/IPA_Downloader) 的衍生作品。
内置的第三方组件：

- [ipatool-cpp](https://github.com/Sorvigolova/ipatool) — MIT
- [libimobiledevice](https://github.com/libimobiledevice/libimobiledevice) / [libplist](https://github.com/libimobiledevice/libplist) — LGPL-2.1
