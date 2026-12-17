import 'dart:convert';
import 'dart:io' as io;

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../models/account_profile.dart';
import '../models/device_models.dart';
import 'system_proxy.dart';

/// 版本号比较：把数字段拆开逐位比较，非数字段按字符串比较。
/// 返回 1 表示 a 新，-1 表示 b 新，0 表示相同。
int compareVersions(String a, String b) {
  final left = _segments(a);
  final right = _segments(b);
  final length = left.length > right.length ? left.length : right.length;
  for (var i = 0; i < length; i++) {
    final l = i < left.length ? left[i] : '0';
    final r = i < right.length ? right[i] : '0';
    final ln = int.tryParse(l);
    final rn = int.tryParse(r);
    int result;
    if (ln != null && rn != null) {
      result = ln.compareTo(rn);
    } else {
      result = l.toLowerCase().compareTo(r.toLowerCase());
    }
    if (result != 0) return result > 0 ? 1 : -1;
  }
  return 0;
}

List<String> _segments(String version) {
  final trimmed = version.trim();
  if (trimmed.isEmpty) return const ['0'];
  // 形如 1.2.3(45) / 1.2.3+build 的尾巴统一按点号拆开。
  final normalized = trimmed.replaceAll(RegExp(r'[^0-9A-Za-z.]+'), '.');
  return normalized.split('.').where((part) => part.isNotEmpty).toList();
}

/// 检查结果：某应用在某账号区服下的最新版本。
class LatestVersionResult {
  final String version;

  const LatestVersionResult(this.version);
}

/// 通过 iTunes lookup 按区服查询 App Store 当前版本，并跨账号轮询。
class UpdateChecker {
  final SystemProxy _systemProxy;

  const UpdateChecker({SystemProxy systemProxy = const SystemProxy()})
      : _systemProxy = systemProxy;

  /// 查询单个 app 在指定区服的最新版本号；查不到返回 null。
  Future<String?> lookupVersion({
    required String appId,
    required String storefront,
  }) async {
    final country = storefront.isEmpty ? 'US' : storefront.toLowerCase();
    final uri = Uri.parse(
      'https://itunes.apple.com/lookup?id=$appId&country=$country',
    );
    try {
      final client = await _client();
      try {
        final response = await client
            .get(uri)
            .timeout(const Duration(seconds: 12));
        if (response.statusCode != 200) return null;
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final results = decoded['results'];
        if (results is! List || results.isEmpty) return null;
        final first = results.first;
        if (first is! Map<String, dynamic>) return null;
        final version = first['version']?.toString() ?? '';
        return version.isEmpty ? null : version;
      } finally {
        client.close();
      }
    } catch (_) {
      return null;
    }
  }

  Future<http.Client> _client() async {
    final proxy = await _systemProxy.url();
    if (proxy == null || proxy.isEmpty) return http.Client();
    final uri = Uri.tryParse(proxy);
    if (uri == null || uri.host.isEmpty) return http.Client();
    // 显式设置代理，覆盖 http 包默认只读环境变量、不读系统代理的行为。
    final inner = io.HttpClient();
    final port = uri.hasPort ? uri.port : 1080;
    inner.findProxy = (_) => 'PROXY ${uri.host}:$port';
    return IOClient(inner);
  }

  /// 跨账号轮询：每个应用依次尝试各账号区服，命中更新即停止该应用的后续检查。
  /// 返回 (应用, 最新版本, 命中账号) 列表。
  Future<List<UpdateCandidate>> check({
    required List<InstalledApp> apps,
    required List<AccountProfile> accounts,
    required String Function(String accountId) accountDescription,
    void Function(String message)? onLog,
  }) async {
    final candidates = <UpdateCandidate>[];
    final available = accounts.where((account) => account.storefront != null).toList();
    if (available.isEmpty) return candidates;

    final checkable = apps.where((app) => app.canCheckUpdates).toList();
    for (var index = 0; index < checkable.length; index++) {
      final app = checkable[index];
      onLog?.call('检查更新 ${index + 1}/${checkable.length}：${app.name}');
      for (final account in available) {
        final latest = await lookupVersion(
          appId: app.appId,
          storefront: account.storefront!,
        );
        if (latest == null) continue;
        if (compareVersions(latest, app.version) > 0) {
          candidates.add(UpdateCandidate(
            appId: app.appId,
            bundleId: app.bundleId,
            name: app.name,
            installedVersion: app.version,
            latestVersion: latest,
            accountId: account.id,
            accountDescription: accountDescription(account.id),
            storefront: account.storefront!,
          ));
          break;
        }
      }
    }
    return candidates;
  }
}
