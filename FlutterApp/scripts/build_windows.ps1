$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$appDir = Split-Path -Parent $scriptDir
$rootDir = Split-Path -Parent $appDir

$version = if ($env:VERSION) { $env:VERSION } else { '1.0.0' }

& (Join-Path $scriptDir 'prepare_assets.ps1')

Push-Location $appDir
try {
  flutter pub get
  flutter build windows --release
} finally {
  Pop-Location
}

$releaseDir = Join-Path $appDir 'build/windows/x64/runner/Release'

# 便携压缩包（保留作为免安装备选）。
$zipPath = Join-Path $rootDir 'IPA-Studio-Windows-x64.zip'
if (Test-Path $zipPath) {
  Remove-Item $zipPath -Force
}
Compress-Archive -Path (Join-Path $releaseDir '*') -DestinationPath $zipPath -CompressionLevel Optimal
Write-Host "==> 便携压缩包：$zipPath"

# 安装程序（Inno Setup 6）。
$iss = Join-Path $scriptDir 'installer.iss'
$iscc = $null
foreach ($candidate in @(
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    "$env:ProgramFiles\Inno Setup 6\ISCC.exe",
    "${env:ProgramFiles(x86)}\Inno Setup 5\ISCC.exe"
  )) {
  if ($candidate -and (Test-Path $candidate)) {
    $iscc = $candidate
    break
  }
}
if (-not $iscc) {
  $cmd = Get-Command iscc.exe -ErrorAction SilentlyContinue
  if ($cmd) { $iscc = $cmd.Source }
}
if (-not $iscc) {
  throw '未找到 Inno Setup 编译器 ISCC.exe，无法生成安装程序。'
}

& $iscc "/DMyAppVersion=$version" $iss
if ($LASTEXITCODE -ne 0) {
  throw "Inno Setup 编译失败，退出码 $LASTEXITCODE"
}
$setupPath = Join-Path $rootDir "IPA-Studio-Setup-$version.exe"
if (-not (Test-Path $setupPath)) {
  throw "未生成安装程序：$setupPath"
}

Write-Host "==> 安装程序：$setupPath"
Write-Host "==> 完成"
