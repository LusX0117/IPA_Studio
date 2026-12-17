# IPA Studio

**中文** ｜ [English](README_EN.md)

把「从 App Store 找回下架或未购买的应用」这件事，做成一个真正能用的桌面应用。

IPA Studio 是一个跨平台桌面客户端，用于搜索 App Store 应用、下载已购买的 IPA（含已下架的历史版本）、管理多账号区服，并通过数据线直接把 IPA 安装到 iPhone。底层复用开源项目 [ipatool-cpp](https://github.com/Sorvigolova/ipatool) 与 [libimobiledevice](https://github.com/libimobiledevice/libimobiledevice)，上层是全新编写的图形界面与下载调度系统。

> 本仓库是 [kda2495/IPA_Downloader](https://github.com/kda2495/IPA_Downloader) 的 fork（二次开发）。上游是一个 PowerShell 命令行脚本；本仓库在它之上补齐了图形界面、并发下载、有线安装与设备更新检查。
>
> 上游 README：[Русский](https://github.com/kda2495/IPA_Downloader/blob/main/README.md) ｜ [English](https://github.com/kda2495/IPA_Downloader/blob/main/README_EN.md)

> **⚠️ 声明：本项目仅供娱乐与学习使用。**
>
> - 代码**全部由 AI 生成**，主要使用 **MiniMax M3**（MiniMax-M3.1-Flash）、**Hy4Flash** 与 **Space Bunny**，其中当前版本的实现与维护由 **MiniMax M3** 主导；全部代码没有经过系统的人工代码审查。
> - 项目不提供任何形式的可用性、稳定性或安全性保证，请勿用于商业或生产环境。
> - 请自行承担使用风险；下载、分发 App 的行为需遵守 Apple 的服务条款及当地法律法规。
> - 请仅用自己拥有或有权访问的 Apple 账号操作，不要用他人的账号或购买凭证。

## 快速开始

| 平台 | 版本 | 下载 |
| --- | --- | --- |
| macOS（Apple Silicon） | 5.7.0 | [IPA-Studio-Native-5.7.0.dmg](https://github.com/LusX0117/IPA_Studio/releases/tag/v5.7.0) |
| Windows（x64） | 5.7.0 | [IPA-Studio-Windows-x64.zip](https://github.com/LusX0117/IPA_Studio/releases/tag/v5.7.0) |

全部历史版本见 [Releases 页面](https://github.com/LusX0117/IPA_Studio/releases)。

macOS 版本为原生 SwiftUI 应用，下载后拖入「应用程序」即可；Windows 版本为免安装压缩包，解压后直接运行 `IPA Studio.exe`。

首次使用需要先添加一个自己的 Apple 账号并完成登录（支持双重认证）。后续的搜索、下载、安装都基于该账号在 App Store 中的购买记录。

## 核心能力

### 搜索与下载

- 按应用名称搜索 App Store，也可以直接粘贴 App Store 链接或 App ID（多个用逗号分隔）。
- 浏览应用的**历史版本**，查看版本号、最低 iOS 要求与发布日期，可下载指定版本或最新版。
- 下载完成后自动读取 IPA 元数据，按可配置的规则重命名（例如附加 App ID、最低 iOS 版本、所属账号）。

### 多账号与区服

- 可添加多个 Apple ID 并一键切换，每个账号的登录状态独立存放。
- 登录成功后自动识别账号所属区服（US / JP / CN 等）并与之绑定。
- 切换账号即切换 App Store 区服。实现思路参考 Asspp 的多区服方案——为每个账号分配独立的 HOME 目录，而不是共用一份 ipatool 凭据。
- 口令按账号存入本机凭据存储，删除账号时一并清除。

### 下载管理

- 独立的「下载管理」页面，同时下载多个 IPA，**并发数 1–5 可设置**，超出上限的任务自动排队。
- 每个任务拥有独立进程句柄、独立临时文件与独立进度采样，互不干扰。
- 实时显示百分比进度与下载速度，支持取消、失败重试、移除记录与清空已完成。
- 页面分为**下载中 / 已下载 / 安装中 / 安装完成**四个页签，任务在下载阶段与安装阶段分别流转，不再弹出完成窗口。
- 遇到「未购买」「地区不可用」「授权失败」等错误时，会弹出账号选择器，可改用其他已保存账号重新下载。
- 任务入队时会快照当时的账号，中途切换账号不会影响已排队的任务。

### 有线安装

- 下载管理页与本地 IPA 页都可以对任意 IPA 执行「安装到手机」。
- 自动扫描已连接设备，并显示**设备名称 + 机型 + UDID 尾号**（例如 `卢尚贤的iPhone · iPhone18,4 · 366A401C`），避免多机混淆。
- 通过内置的 `ideviceinstaller` 经 USB / Wi-Fi 完成安装，走的是与 iTunes、Finder、Xcode 同源的官方设备服务通道。
- 安装任务**串行排队**，一次只装一个；安装过程用加载圆圈加设备名称表示，不显示百分比进度条。
- 设置中开启「下载完成后自动安装到手机」后，下载结束会自动安装到已连接设备（优先 USB），无需手动选择。

### 设备与更新检查

- 连接 iPhone 后自动读取已安装应用及版本号，按设备 UDID 分别保存快照。
- 点「检查更新」后，按各账号区服逐个比对 App Store 最新版本，检查过程有实时进度提示。
- 发现更新后列出候选清单，勾选即以命中账号下载。

### 本地 IPA 管理

- 扫描下载目录，按版本规则列出已保存的 IPA。
- Windows 支持打开文件、复制路径、在资源管理器中定位；macOS 支持 AirDrop 与系统分享、在 Finder 中定位；两端均可删除。

### 其他

- 浅色 / 深色 / 跟随系统三种主题（Windows 版），macOS 跟随系统外观。
- 系统代理自动透传，无需手动配置。
- 运行日志可一键复制，便于排查问题。

## 两个版本

|  | Flutter 版 | SwiftUI 原生版 |
| --- | --- | --- |
| 目录 | `FlutterApp/` | `IPAStudio/` |
| 目标平台 | 仅 Windows | 仅 macOS |
| 技术栈 | Flutter / Dart 3.4+ | SwiftUI / SwiftPM |
| 窗口 | 自绘侧边栏 | 原生 AppKit 侧边栏 |
| 外观 | 浅色 / 深色 / 跟随系统 | 跟随系统 |
| 产物 | 免安装 ZIP | 原生 DMG |
| 架构 | x64 | Apple Silicon (arm64) |

两者共用同一套视觉语言：渐变品牌标识、卡片化信息分区、状态标签、独立进度卡与两阶段登录弹窗。

## 技术组成

| 组件 | 用途 | 许可证 |
| --- | --- | --- |
| [ipatool-cpp](https://github.com/Sorvigolova/ipatool) 1.3.7 | App Store 登录、搜索、购买记录下载 | MIT |
| [libimobiledevice](https://github.com/libimobiledevice/libimobiledevice) 1.0.6 | 设备发现、已装应用读取 | LGPL-2.1 |
| [libplist](https://github.com/libimobiledevice/libplist) 2.0.12 | plist 解析 | LGPL-2.1 |

`MainApp/` 目录内置上述二进制（macOS arm64 / amd64、Windows x64、Linux x64），应用启动时按平台定位对应引擎。

## 目录结构

```
FlutterApp/                    Flutter Windows 桌面应用
  lib/
    models/                   数据模型（应用、账号、任务、设备、设置）
    services/                 ipatool 封装、进程执行、IPA 读取、凭据、代理、平台操作
      device_client.dart        设备与已装应用读取（libimobiledevice）
      update_checker.dart       跨账号轮询更新检查
    state/                    全局状态、下载队列与安装队列
    theme/                    统一主题与配色
    views/                    界面组件（搜索、下载管理、设备、本地 IPA、设置等）
  scripts/                    Windows 资源准备、图标安装与构建脚本
  assets/AppsList.txt         本地应用清单（构建时从 Files/ 复制）
  assets/engine/windows/      构建时复制的 Windows 引擎与依赖库（不入库）
  assets/icon/                应用图标（Windows ICO）
IPAStudio/                     SwiftUI 原生版（macOS，参与发布）
  Sources/IPAStudio/Views/Design/   macOS 端设计组件
  build_app.sh                构建 .app
  make_dmg.sh                 打包 DMG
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
- 安装的是 App Store 正版 IPA，**不做重签名**，因此设备需登录当初下载该包时使用的 Apple ID；非 App Store 来源的 IPA 不在本工具的处理范围内。

## 开发说明

- 这是**一个娱乐性质的项目**，目的只是验证「让 AI 从零写一个跨平台桌面应用」能做到什么程度。
- 仓库中的 Flutter 版、SwiftUI 原生版、界面设计、构建脚本与 GitHub Actions 工作流，**均由 AI 生成**。
- 主要使用的模型：**MiniMax M3**（MiniMax-M3.1-Flash）、**Hy4Flash**、**Space Bunny**。
- 当前版本的功能实现、缺陷修复与发布由 **MiniMax M3**（MiniMax-M3.1-Flash）主导完成，架构设计与视觉规范在前序版本中由 **Hy4Flash** 与 **Space Bunny** 参与搭建。
- 由于没有人工逐行审查，代码风格、错误处理、边界条件都可能存在明显缺陷。发现问题欢迎提 Issue，但不保证修复。
- 不建议把这个项目当作工程实践参考，也不建议在其基础上做严肃的二次开发。

## 授权

MIT，见 [LICENSE](LICENSE)。

本项目是 [kda2495/IPA_Downloader](https://github.com/kda2495/IPA_Downloader) 的衍生作品。
内置的第三方组件：

- [ipatool-cpp](https://github.com/Sorvigolova/ipatool) — MIT
- [libimobiledevice](https://github.com/libimobiledevice/libimobiledevice) / [libplist](https://github.com/libimobiledevice/libplist) — LGPL-2.1
