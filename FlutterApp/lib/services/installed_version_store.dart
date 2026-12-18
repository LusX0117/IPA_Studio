import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// 记录每台设备上通过本应用安装成功的 App 对应的「商店版本」。
///
/// 用来替代设备读出的 CFBundleShortVersionString 参与更新比对，
/// 避免部分 App 的商店版本（如 1.7.361）与包内版本（如 0.4.2435）
/// 编号体系不一致，导致装了最新版仍被判为需要更新。
///
/// 存储格式：`{ "设备UDID": { "bundleId": "商店版本" } }`。
class InstalledVersionStore {
  const InstalledVersionStore();

  Future<File> _file() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory('${support.path}${Platform.pathSeparator}IPA Studio');
    if (!dir.existsSync()) await dir.create(recursive: true);
    return File('${dir.path}${Platform.pathSeparator}installed_versions.json');
  }

  Future<Map<String, Map<String, String>>> load() async {
    try {
      final file = await _file();
      if (!file.existsSync()) return {};
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return {};
      final result = <String, Map<String, String>>{};
      decoded.forEach((udid, value) {
        if (value is! Map) return;
        result[udid.toString()] = value.map(
          (bundleId, version) => MapEntry(bundleId.toString(), version.toString()),
        );
      });
      return result;
    } catch (_) {
      return {};
    }
  }

  Future<void> save(Map<String, Map<String, String>> values) async {
    try {
      final file = await _file();
      await file.writeAsString(jsonEncode(values), flush: true);
    } catch (_) {
      // 存储失败不影响主流程。
    }
  }
}
