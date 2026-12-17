# IPA Studio

[中文](README.md) ｜ **English**

Turning "recovering an app you bought on the App Store but that has since been removed" into a desktop application people can actually use.

IPA Studio is a cross-platform desktop client for searching the App Store, downloading the IPAs you have purchased (including historical versions that were delisted), managing multiple accounts and storefronts, and installing an IPA onto an iPhone over a USB cable. The engine layer is built on the open-source [ipatool-cpp](https://github.com/Sorvigolova/ipatool) and [libimobiledevice](https://github.com/libimobiledevice/libimobiledevice) projects; everything above it — the user interface and the download scheduling system — is written from scratch.

> This repository is a fork (secondary development) of [kda2495/IPA_Downloader](https://github.com/kda2495/IPA_Downloader). Upstream is a PowerShell command-line script; this fork adds a graphical interface, concurrent downloads, wired installation and device update checking on top of it.
>
> Upstream README: [Русский](https://github.com/kda2495/IPA_Downloader/blob/main/README.md) ｜ [English](https://github.com/kda2495/IPA_Downloader/blob/main/README_EN.md)

> **⚠️ Disclaimer: this project is for entertainment and learning purposes only.**
>
> - The code is **entirely AI-generated**, primarily using **MiniMax M3** (MiniMax-M3.1-Flash), **Hy4Flash** and **Space Bunny**, with the current implementation and maintenance led by **MiniMax M3**; none of the code has undergone systematic human code review.
> - The project provides no guarantee of usability, stability or security. Do not use it in commercial or production environments.
> - Use it at your own risk; downloading and distributing apps must comply with Apple's Terms of Service and local laws.
> - Only operate with Apple accounts you own or are authorized to access. Do not use someone else's account or purchase receipts.

## Getting Started

| Platform | Version | Download |
| --- | --- | --- |
| macOS (Apple Silicon) | 5.7.0 | [IPA-Studio-Native-5.7.0.dmg](https://github.com/LusX0117/IPA_Studio/releases/tag/v5.7.0) |
| Windows (x64) | 5.7.0 | [IPA-Studio-Windows-x64.zip](https://github.com/LusX0117/IPA_Studio/releases/tag/v5.7.0) |

Every previous build is available on the [Releases page](https://github.com/LusX0117/IPA_Studio/releases).

The macOS build is a native SwiftUI app — drag it into Applications and you are done. The Windows build is a portable ZIP: extract it and run `IPA Studio.exe`.

On first launch you need to add one of your own Apple accounts and sign in (two-factor authentication is supported). Everything afterwards — searching, downloading, installing — is based on that account's App Store purchase history.

## What It Does

### Search and download

- Search the App Store by app name, or paste an App Store link / App ID directly (multiple values separated by commas).
- Browse an app's **historical versions**, with version number, minimum iOS requirement and release date, and download either a specific version or the latest one.
- Once a download finishes, the IPA metadata is read automatically and the file is renamed according to configurable rules (for example appending the App ID, minimum iOS version or owning account).

### Multiple accounts and storefronts

- Add several Apple IDs and switch between them with one click; each account keeps its own login state.
- After a successful sign-in the account's storefront (US / JP / CN …) is detected automatically and bound to it.
- Switching accounts switches the App Store storefront. The approach follows Asspp's multi-storefront design — each account gets its own HOME directory instead of sharing one set of ipatool credentials.
- Passwords live in the machine's credential store per account and are removed together with the account.

### Download management

- A dedicated "Downloads" page downloads several IPAs at once. **Concurrency is configurable from 1 to 5**, and the overflow is queued automatically.
- Every task gets its own process handle, its own temporary file and its own progress sampling, so tasks never interfere with each other.
- Real-time percentage progress and download speed, with cancel, retry on failure, remove record and clear finished entries.
- The page is split into four tabs — **Downloading / Downloaded / Installing / Installed** — and tasks move through the download stage and the install stage separately. No more completion popup.
- When an app is not purchased, unavailable in the storefront, or authorization fails, an account picker appears so you can retry the download with another saved account.
- The account is snapshotted when a task is enqueued, so switching accounts mid-flight does not affect already queued tasks.

### Wired installation

- Both the Downloads page and the Local IPA page can install any IPA to an iPhone.
- Connected devices are scanned automatically and shown as **device name + model + UDID suffix** (for example `卢尚贤的iPhone · iPhone18,4 · 366A401C`), so you always know which phone is which.
- Installation runs through the bundled `ideviceinstaller` over USB / Wi-Fi, using the same official device service channel as iTunes, Finder and Xcode.
- Installations run as a **serial queue**, one at a time. The process is represented by a spinner plus the device name rather than a percentage progress bar.
- With "install automatically after download" enabled in Settings, a finished download is installed to the connected device (USB preferred) without any further input.

### Devices and update checks

- After an iPhone is connected, the installed apps and their versions are read automatically and a snapshot is stored per device UDID.
- Pressing "Check for updates" compares the latest App Store versions storefront by storefront for each account, with live progress while it runs.
- Available updates are listed, and the selected ones are downloaded with the matched account.

### Local IPA library

- The download directory is scanned and the saved IPAs are listed according to the version rules.
- On Windows you can open the file, copy its path or reveal it in Explorer; on macOS you get AirDrop / system share and reveal in Finder. Both editions can delete files.

### Everything else

- Light / dark / follow-system themes on Windows; macOS follows the system appearance.
- System proxy settings are passed through automatically — no manual configuration needed.
- The run log can be copied with one click to make troubleshooting easier.

## The Two Editions

|  | Flutter | SwiftUI native |
| --- | --- | --- |
| Directory | `FlutterApp/` | `IPAStudio/` |
| Target platform | Windows only | macOS only |
| Stack | Flutter / Dart 3.4+ | SwiftUI / SwiftPM |
| Window | Custom-drawn sidebar | Native AppKit sidebar |
| Appearance | Light / dark / follow-system | Follows the system |
| Artifact | Portable ZIP | Native DMG |
| Architecture | x64 | Apple Silicon (arm64) |

Both share the same visual language: a gradient brand mark, card-based information sections, status tags, a standalone progress card and a two-stage login dialog.

## Under the Hood

| Component | Purpose | License |
| --- | --- | --- |
| [ipatool-cpp](https://github.com/Sorvigolova/ipatool) 1.3.7 | App Store sign-in, search, purchase-history downloads | MIT |
| [libimobiledevice](https://github.com/libimobiledevice/libimobiledevice) 1.0.6 | Device discovery, installed-app reading | LGPL-2.1 |
| [libplist](https://github.com/libimobiledevice/libplist) 2.0.12 | plist parsing | LGPL-2.1 |

The `MainApp/` directory ships these binaries (macOS arm64 / amd64, Windows x64, Linux x64); the app locates the right one for the current platform at startup.

## Repository Layout

```
FlutterApp/                    Flutter Windows desktop application
  lib/
    models/                   Data models (app, account, task, device, settings)
    services/                 ipatool wrapper, process execution, IPA reading, credentials, proxy, platform helpers
      device_client.dart        Device and installed-app reading (libimobiledevice)
      update_checker.dart       Update check polling across accounts
    state/                    Global state, download queue and install queue
    theme/                    Shared theme and color palette
    views/                    UI components (search, downloads, devices, local IPA, settings, …)
  scripts/                    Windows asset preparation, icon install and build scripts
  assets/AppsList.txt         Local app catalog (copied from Files/ at build time)
  assets/engine/windows/      Windows engine and dependency libraries copied at build time (not committed)
  assets/icon/                Application icon (Windows ICO)
IPAStudio/                     SwiftUI native edition (macOS, part of releases)
  Sources/IPAStudio/Views/Design/   macOS design components
  build_app.sh                Builds the .app bundle
  make_dmg.sh                 Packages the DMG
IPA_Downloader.ps1             Upstream PowerShell script (unchanged)
MainApp/                       Bundled binaries (ipatool-cpp, libimobiledevice, etc., unchanged)
Start_IPA_Downloader_*.{sh,bat,command}   Upstream launchers (unchanged)
Files/AppsList.txt             Local app catalog
```

## Building Locally

### Windows (Flutter)

Requires the Flutter SDK (Dart 3.4+) and Windows 10+. The build script copies ipatool and its dependency libraries from `MainApp/windows_amd64/` into `FlutterApp/assets/engine/windows/`, and runs `flutter create --platforms=windows` to generate the Runner project when the native directory is missing.

```powershell
$env:VERSION = "5.7.0"
.\FlutterApp\scripts\build_windows.ps1
```

The output is `IPA-Studio-Windows-x64.zip` in the repository root.

### macOS (SwiftUI native)

Requires macOS 13+ and Xcode.

```bash
SWIFT_BUILD_FLAGS=--disable-sandbox ./IPAStudio/build_app.sh
./IPAStudio/make_dmg.sh 5.7.0
mv IPA-Studio-5.7.0.dmg IPA-Studio-Native-5.7.0.dmg
```

For local development you can point the app at an engine outside the repository with the `IPATOOL_PATH` environment variable.

## Automated Build and Release

The repository includes the GitHub Actions workflow `.github/workflows/release.yml`. Pushing a version tag builds both artifacts in parallel — a Flutter Windows ZIP and a native SwiftUI macOS DMG — and publishes them into a single Release.

**Method 1: push a tag (recommended)**

```bash
git tag v5.7.0
git push origin v5.7.0
```

Both `v5.7.0` and `5.7.0` are accepted tag formats. The workflow triggers automatically and the Release contains:

- `IPA-Studio-Native-5.7.0.dmg` (native SwiftUI edition, macOS)
- `IPA-Studio-Windows-x64.zip` (Flutter edition, Windows)

**Method 2: manual trigger**

Open the Actions page, pick the Release workflow, enter a version number and run it. The artifacts are published as a **draft Release** — review it and publish manually when you are happy.

If a Release with the same name already exists, the workflow overwrites the assets inside it and will not fail on repeated runs.

## Using the PowerShell Script

See the upstream README for the original usage.

```bash
./Start_IPA_Downloader_macOS.command
```

## Known Limitations

- The Flutter edition targets Windows only; on macOS use the native `IPAStudio` edition.
- The macOS DMG is built for Apple Silicon (arm64); the Windows archive is x64.
- Both applications are ad-hoc signed / unsigned, so distributing them to other users requires you to do code signing yourself; the Windows build may trigger a SmartScreen warning.
- Download progress is driven by ipatool's progress output; progress for historical versions may be less accurate than for the latest release.
- Account credentials are encrypted and stored by ipatool in a machine-bound way, so they **cannot be migrated between machines** and you have to sign in again on a new machine; switching between accounts on the same machine needs no repeated sign-in.
- The installed files are genuine App Store IPAs and are **not re-signed**, so the device must be signed in with the Apple ID that originally downloaded the package. IPAs from sources other than the App Store are out of scope for this tool.

## Development Notes

- This is **an entertainment project**. Its only purpose is to explore how far "let an AI write a cross-platform desktop application from scratch" can go.
- The Flutter edition, the SwiftUI native edition, the UI design, the build scripts and the GitHub Actions workflow in this repository are **all AI-generated**.
- Main models used: **MiniMax M3** (MiniMax-M3.1-Flash), **Hy4Flash**, **Space Bunny**.
- Feature implementation, bug fixes and releases in the current version are led by **MiniMax M3** (MiniMax-M3.1-Flash); the architecture and visual design of earlier versions were built with **Hy4Flash** and **Space Bunny**.
- Without line-by-line human review, code style, error handling and edge cases may contain obvious defects. Issues are welcome, but fixes are not guaranteed.
- This project is not meant to serve as an engineering reference, and serious secondary development on top of it is not recommended.

## License

MIT, see [LICENSE](LICENSE).

This project is a derivative work of [kda2495/IPA_Downloader](https://github.com/kda2495/IPA_Downloader).
Bundled third-party components:

- [ipatool-cpp](https://github.com/Sorvigolova/ipatool) — MIT
- [libimobiledevice](https://github.com/libimobiledevice/libimobiledevice) / [libplist](https://github.com/libimobiledevice/libplist) — LGPL-2.1
