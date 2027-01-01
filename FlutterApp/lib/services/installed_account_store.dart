import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// 记录每台设备上通过本应用安装成功的 App 对应的「下载账号」。
///
/// 检查更新时优先用同一个账号，避免换号后更新下载与购买账号不一致。
/// 存储格式：`{ "设备UDID": { "bundleId": "账号id" } }`。
class InstalledAccountStore {
  const InstalledAccountStore();

  Future<File> _file() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory('${support.path}${Platform.pathSeparator}IPA Studio');
    if (!dir.existsSync()) await dir.create(recursive: true);
    return File('${dir.path}${Platform.pathSeparator}installed_accounts.json');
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
          (bundleId, accountId) =>
              MapEntry(bundleId.toString(), accountId.toString()),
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
