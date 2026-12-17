# IPA Studio

[中文](README.md) ｜ **English**

This repository is a fork (secondary development) of [kda2495/IPA_Downloader](https://github.com/kda2495/IPA_Downloader).

> Upstream README: [Русский](https://github.com/kda2495/IPA_Downloader/blob/main/README.md) ｜ [English](https://github.com/kda2495/IPA_Downloader/blob/main/README_EN.md)
> This page documents the desktop applications added in this fork; for the full documentation of the PowerShell script, see the upstream README.

> **⚠️ Disclaimer: this project is for entertainment and learning purposes only.**
>
> - The code is **entirely AI-generated**, primarily using **Hy4Flash**, **MiniMax M4** and **Space Bunny**, and has not undergone systematic human code review.
> - The project provides no guarantee of usability, stability or security. Do not use it in commercial or production environments.
> - Use it at your own risk; downloading and distributing apps must comply with Apple's Terms of Service and local laws.
> - Only operate with Apple accounts you own or are authorized to access. Do not use someone else's account or purchase receipts.

The repository ships two desktop applications, both reusing the bundled `ipatool-cpp` download engine:

- **Flutter edition** (`FlutterApp/`): **Windows only**, with light / dark / follow-system themes.
- **SwiftUI native edition** (`IPAStudio/`): **macOS only**, using a native AppKit window.

Both share the same visual language: a gradient brand mark, card-based information sections, status tags, a standalone progress card and a two-stage login dialog. The original PowerShell script, launchers and bundled binaries all remain usable.

## Features

- **Wired (USB) installation**: from both the Downloads page and the Local IPA page you can pick "Install to iPhone". The app scans connected devices automatically and shows device name + model + UDID suffix, then installs the IPA over USB / Wi-Fi through `ideviceinstaller`. Installations run as a serial queue (one at a time) with a spinner and the target device name; after a download finishes it can install automatically to a connected device (USB preferred, can be disabled in Settings). The download manager is split into four tabs — "Downloading / Downloaded / Installing / Installed" — and no longer pops up a completion dialog.
- **Switch accounts on download failure**: when an app is not purchased, unavailable in the storefront, or authorization fails, an account picker appears so you can retry the download with another saved account.
- **Device & update check**: after an iPhone is connected, the installed apps and their versions are read automatically, and a snapshot is stored per device UDID. Pressing "Check for updates" compares the latest App Store versions storefront by storefront for each account; available updates are listed, and the selected ones are downloaded with the matched account.
- **Multi-account management**: add multiple Apple IDs and switch with one click; each account keeps its own login state, and switching accounts switches the App Store storefront (inspired by Asspp's multi-storefront approach, implemented by assigning each account an independent HOME directory).
- Apple account sign-in; the verification code field only appears when the account actually requires two-factor authentication.
- After a successful sign-in the account's storefront (US / JP / CN …) is detected automatically and bound to that account.
- Passwords are stored in the machine's credential store per account, and are removed together with the account.
- Search the App Store by app name, or paste an App Store link / App ID directly (multiple values separated by commas).
- Browse historical versions (version number, minimum iOS, release date) and download a specific version or the latest one.
- **Download manager**: a dedicated "Downloads" page supports downloading multiple IPAs at once (concurrency configurable from 1 to 5), with the overflow queued automatically; it shows real-time percentage progress and speed, and supports cancel, retry on failure, removing a record and clearing finished entries.
- After a download finishes, the IPA metadata is read and the file is renamed according to the naming rules.
- Local IPA management: on Windows you can open the file, copy the path or reveal it in Explorer; on macOS you get AirDrop / system share and reveal in Finder; both editions can delete files.
- Light / dark / follow-system themes on Windows; macOS follows the system appearance.
- System proxy settings are passed through automatically, and the run log can be copied.
- The download queue snapshots the account at enqueue time, so switching accounts mid-flight does not affect already queued tasks.
- Windows produces a portable ZIP archive; macOS produces a native SwiftUI DMG.

## Repository Layout

```
FlutterApp/                    Flutter Windows desktop application
  lib/
    models/                   Data models
    services/                 ipatool wrapper, process execution, IPA reading, credentials, proxy, platform helpers
    state/                    Global state and the download queue
    theme/                    Shared theme and color palette
    views/                    UI components
  scripts/                    Windows asset preparation, icon install and build scripts
  lib/services/device_client.dart   Device and installed-app reading (libimobiledevice)
  lib/services/update_checker.dart  Update check polling across accounts
  assets/AppsList.txt         Local app catalog (copied from Files/ at build time)
  assets/engine/windows/      Windows engine and dependency libraries copied at build time (not committed)
  assets/icon/                Application icon (Windows ICO)
IPAStudio/                     SwiftUI native edition (macOS, part of releases)
  Sources/IPAStudio/Views/Design/   macOS design components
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

## Development Notes

- This is **an entertainment project**. Its only purpose is to explore how far "let an AI write a cross-platform desktop application from scratch" can go.
- The Flutter edition, the SwiftUI native edition, the UI design, the build scripts and the GitHub Actions workflow in this repository are **all AI-generated**.
- Main models used: **Hy4Flash**, **MiniMax M4**, **Space Bunny**.
- Without line-by-line human review, code style, error handling and edge cases may contain obvious defects. Issues are welcome, but fixes are not guaranteed.
- This project is not meant to serve as an engineering reference, and serious secondary development on top of it is not recommended.

## License

MIT, see [LICENSE](LICENSE).

This project is a derivative work of [kda2495/IPA_Downloader](https://github.com/kda2495/IPA_Downloader).
Bundled third-party components:

- [ipatool-cpp](https://github.com/Sorvigolova/ipatool) — MIT
- [libimobiledevice](https://github.com/libimobiledevice/libimobiledevice) / [libplist](https://github.com/libimobiledevice/libplist) — LGPL-2.1
