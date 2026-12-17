#!/bin/zsh
set -e

PROJECT_DIR="${0:A:h}"
ROOT_DIR="${PROJECT_DIR:h}"
APP_NAME="IPA Studio"
APP_BUNDLE="${ROOT_DIR}/${APP_NAME}.app"
ENGINE_DIR="${ROOT_DIR}/MainApp/macOS_arm64"
IPATOOL_SRC="${ENGINE_DIR}/ipatool-cpp-1.3.7-macOS-arm64"
APPS_LIST_SRC="${ROOT_DIR}/Files/AppsList.txt"

echo "==> Building SwiftUI app"
# 本机开发时 SwiftPM 沙箱可能与系统沙箱冲突，可用 SWIFT_BUILD_FLAGS=--disable-sandbox 绕过。
swift build ${SWIFT_BUILD_FLAGS:-} --package-path "$PROJECT_DIR" -c release

echo "==> Assembling ${APP_NAME}.app"
rm -rf "$APP_BUNDLE"
mkdir -p "${APP_BUNDLE}/Contents/MacOS" "${APP_BUNDLE}/Contents/Resources"
cp "${PROJECT_DIR}/.build/release/IPAStudio" "${APP_BUNDLE}/Contents/MacOS/IPAStudio"
cp "${PROJECT_DIR}/Info.plist" "${APP_BUNDLE}/Contents/Info.plist"
cp "${PROJECT_DIR}/AppIcon.icns" "${APP_BUNDLE}/Contents/Resources/AppIcon.icns"
cp "$IPATOOL_SRC" "${APP_BUNDLE}/Contents/Resources/ipatool-cpp-arm64"
cp "$APPS_LIST_SRC" "${APP_BUNDLE}/Contents/Resources/AppsList.txt"

# 设备读取工具放在 MacOS 目录：它们的 @rpath 是 @executable_path，
# 与 ipatool 主程序同目录即可加载随附的 dylib（见下方复制）。
for TOOL in idevice_id ideviceinfo ideviceinstaller; do
  cp "${ENGINE_DIR}/${TOOL}" "${APP_BUNDLE}/Contents/MacOS/${TOOL}"
done
for LIB in libimobiledevice-1.0.6.dylib libplist-2.0.12.dylib; do
  cp "${ENGINE_DIR}/${LIB}" "${APP_BUNDLE}/Contents/MacOS/${LIB}"
done

chmod +x "${APP_BUNDLE}/Contents/MacOS/IPAStudio" "${APP_BUNDLE}/Contents/Resources/ipatool-cpp-arm64" \
  "${APP_BUNDLE}/Contents/MacOS/idevice_id" "${APP_BUNDLE}/Contents/MacOS/ideviceinfo" \
  "${APP_BUNDLE}/Contents/MacOS/ideviceinstaller"

echo "==> Signing app (ad-hoc)"
# 先签嵌套的可执行文件，再签外层应用；--deep 对嵌套二进制不可靠。
codesign --force --sign - "${APP_BUNDLE}/Contents/Resources/ipatool-cpp-arm64"
for TOOL in idevice_id ideviceinfo ideviceinstaller; do
  codesign --force --sign - "${APP_BUNDLE}/Contents/MacOS/${TOOL}"
done
codesign --force --sign - "$APP_BUNDLE"

echo "==> Done: ${APP_BUNDLE}"
