$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$appDir = Split-Path -Parent $scriptDir
$rootDir = Split-Path -Parent $appDir

New-Item -ItemType Directory -Force -Path (Join-Path $appDir 'assets/engine/windows') | Out-Null

Copy-Item (Join-Path $rootDir 'MainApp/windows_amd64/ipatool-cpp-1.3.7-windows-amd64.exe') (Join-Path $appDir 'assets/engine/windows/ipatool-cpp-1.3.7-windows-amd64.exe') -Force
Copy-Item (Join-Path $rootDir 'MainApp/windows_amd64/libimobiledevice-1.0.dll') (Join-Path $appDir 'assets/engine/windows/libimobiledevice-1.0.dll') -Force
Copy-Item (Join-Path $rootDir 'MainApp/windows_amd64/libplist-2.0.dll') (Join-Path $appDir 'assets/engine/windows/libplist-2.0.dll') -Force

# 设备读取工具：枚举设备、读取设备信息、列出已安装应用。
foreach ($tool in @('idevice_id.exe', 'ideviceinfo.exe', 'ideviceinstaller.exe')) {
  Copy-Item (Join-Path $rootDir "MainApp/windows_amd64/$tool") (Join-Path $appDir "assets/engine/windows/$tool") -Force
}

Copy-Item (Join-Path $rootDir 'Files/AppsList.txt') (Join-Path $appDir 'assets/AppsList.txt') -Force

if (-not (Test-Path (Join-Path $appDir 'windows'))) {
  Write-Host '==> 生成 Flutter Windows 原生目录'
  flutter create --platforms=windows --project-name ipa_studio $appDir
}

& (Join-Path $scriptDir 'install_icons.ps1')
