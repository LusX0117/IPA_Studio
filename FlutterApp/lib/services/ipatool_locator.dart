import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Flutter 桌面版只负责 Windows；macOS 由 IPA Studio 原生版承载。
class IpatoolLocator {
  static const environmentKey = 'IPATOOL_PATH';
  static const executableWindows = 'ipatool-cpp-1.3.7-windows-amd64.exe';

  static const windowsFiles = [
    executableWindows,
    'libimobiledevice-1.0.dll',
    'libplist-2.0.dll',
    // 设备读取工具（与 ipatool 放在同一 engine 目录）。
    'idevice_id.exe',
    'ideviceinfo.exe',
    'ideviceinstaller.exe',
  ];

  const IpatoolLocator();

  static String get executableName => executableWindows;

  Future<String?> prepare() async {
    if (!Platform.isWindows) return null;

    final override = Platform.environment[environmentKey];
    if (override != null && override.isNotEmpty) {
      final file = File(override);
      return file.existsSync() ? file.absolute.path : null;
    }

    final support = await getApplicationSupportDirectory();
    final target = Directory('${support.path}${Platform.pathSeparator}engine');
    if (!target.existsSync()) {
      await target.create(recursive: true);
    }

    for (final name in windowsFiles) {
      final destination = File('${target.path}${Platform.pathSeparator}$name');
      final data = await rootBundle.load('assets/engine/windows/$name');
      final bytes =
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      if (!destination.existsSync() || destination.lengthSync() != bytes.length) {
        await destination.writeAsBytes(bytes, flush: true);
      }
    }

    final executable = File(
      '${target.path}${Platform.pathSeparator}${executableName}',
    );
    return executable.existsSync() ? executable.absolute.path : null;
  }
}
