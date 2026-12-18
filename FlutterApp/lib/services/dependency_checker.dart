import 'dart:io';

import 'device_client.dart';
import 'ipatool_locator.dart';

/// Windows 端依赖检测结果。
class DependencyStatus {
  /// 内置工具（idevice_*.exe 与依赖 DLL）是否齐全。
  final bool toolsReady;
  /// Apple Mobile Device Service（iTunes/AMDS）是否安装并在运行。
  final bool appleServiceReady;
  /// 检测的原始说明，便于展示细节。
  final String detail;

  const DependencyStatus({
    required this.toolsReady,
    required this.appleServiceReady,
    this.detail = '',
  });

  bool get allReady => toolsReady && appleServiceReady;
}

/// 检查 Windows 有线安装所需的依赖。
///
/// 工具本身随应用打包，但 libimobiledevice 在 Windows 上依赖
/// Apple Mobile Device Service（随 iTunes / Apple Mobile Device Support 安装）
/// 提供 usbmuxd 通道；缺它会导致设备通信失败或安装工具无法启动。
class DependencyChecker {
  final DeviceClient devices;
  final String? enginePath;

  const DependencyChecker({
    required this.devices,
    required this.enginePath,
  });

  static const itunesUrl =
      'https://support.apple.com/zh-cn/HT210384';
  static const appleMobileDeviceSupportUrl =
      'https://support.apple.com/zh-cn/HT209161';

  Future<DependencyStatus> check() async {
    final toolsReady = devices.toolsAvailable(enginePath);
    final apple = await _checkAppleService();
    return DependencyStatus(
      toolsReady: toolsReady,
      appleServiceReady: apple.installed,
      detail: apple.detail,
    );
  }

  Future<_AppleService> _checkAppleService() async {
    if (!Platform.isWindows) {
      // 非 Windows 由原生版承载，libimobiledevice 通过系统库工作，无需 AMDS。
      return const _AppleService(true, '当前系统无需 iTunes 组件');
    }
    // 先查服务状态：RUNNING 表示已安装且正在运行。
    try {
      final result = await Process.run(
        'sc',
        ['query', 'Apple Mobile Device Service'],
        runInShell: true,
      );
      final text = '${result.stdout ?? ''}${result.stderr ?? ''}';
      final lower = text.toLowerCase();
      if (lower.contains('running')) {
        return const _AppleService(true, 'Apple Mobile Device Service 正在运行');
      }
      if (lower.contains('stopped') || lower.contains('state')) {
        return const _AppleService(false, 'Apple Mobile Device Service 未运行');
      }
      if (lower.contains('unknown') || lower.contains('does not exist') ||
          lower.contains('失败') || lower.contains('1053') ||
          lower.contains('1060')) {
        return const _AppleService(false, '未安装 Apple Mobile Device Service');
      }
    } catch (_) {
      // 继续用文件路径兜底。
    }
    // 兜底：检查 AMDS 可执行文件与常见安装目录。
    final paths = <String>[
      r'C:\Program Files\Common Files\Apple\Mobile Device Support\AppleMobileDeviceService.exe',
      r'C:\Program Files (x86)\Common Files\Apple\Mobile Device Support\AppleMobileDeviceService.exe',
    ];
    for (final path in paths) {
      if (File(path).existsSync()) {
        return const _AppleService(true, '已检测到 Apple Mobile Device Support');
      }
    }
    return const _AppleService(false, '未检测到 iTunes / Apple Mobile Device Support');
  }

  /// 用系统默认浏览器打开依赖安装说明。
  Future<void> openInstallGuide() async {
    final url = itunesUrl;
    try {
      if (Platform.isWindows) {
        await Process.run('cmd', ['/c', 'start', '', url], runInShell: true);
      } else if (Platform.isMacOS) {
        await Process.run('open', [url]);
      } else {
        await Process.run('xdg-open', [url]);
      }
    } catch (_) {
      // 打开失败不影响主流程，界面会同时展示可复制的网址。
    }
  }
}

class _AppleService {
  final bool installed;
  final String detail;
  const _AppleService(this.installed, this.detail);
}
