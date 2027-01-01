import 'dart:convert';
import 'dart:io' as io;

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../models/account_profile.dart';
import '../models/device_models.dart';
import 'system_proxy.dart';

/// 判断商店版本 latest 是否比设备上已装版本更新。
///
/// 部分 App 的商店对外版本与包内 CFBundleShortVersionString 编号体系不同
/// （如夸克网盘商店 10.23.5.1100、short 10.23.5、build 10.23.5.1100），
/// 仅比 short 会误报；因此 build 号形如语义版本（带点号分段，如 10.23.5.1100）
/// 时也参与比对，任一字段已覆盖商店版本即视为已最新。
/// 纯数字 build（如 758、202612162205）编号体系与商店版本无关，不参与比对。
bool isUpdateAvailable({
  required String latest,
  required String installedVersion,
  String buildVersion = '',
  DateTime? installedAt,
  DateTime? releasedAt,
}) {
  if (latest.trim().isEmpty) return false;
  if (compareVersions(latest, installedVersion) <= 0) return false;
  final build = buildVersion.trim();
  if (build.isNotEmpty &&
      build.contains('.') &&
      compareVersions(latest, build) <= 0) {
    return false;
  }
  // 安装时间不早于当前商店版本发布时间，说明装的就是当前版本，
  // 版本号体系不同也不应误报（如 Notion 商店 1.7.361、包内 0.4.2435）。
  if (installedAt != null && releasedAt != null &&
      !installedAt.isBefore(releasedAt)) {
    return false;
  }
  return true;
}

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

/// App Store 查询到的版本信息。
class StoreVersionInfo {
  final String version;
  /// 当前版本发布日期（currentVersionReleaseDate）。
  final DateTime? releaseDate;

  const StoreVersionInfo({required this.version, this.releaseDate});
}

/// 通过 iTunes lookup 按区服查询 App Store 当前版本，并跨账号轮询。
class UpdateChecker {
  final SystemProxy _systemProxy;

  const UpdateChecker({SystemProxy systemProxy = const SystemProxy()})
      : _systemProxy = systemProxy;

  /// 查询单个 app 在指定区服的最新版本与发布日期；查不到返回 null。
  Future<StoreVersionInfo?> lookupVersion({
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
        if (version.isEmpty) return null;
        return StoreVersionInfo(
          version: version,
          releaseDate: DateTime.tryParse(
            first['currentVersionReleaseDate']?.toString() ?? '',
          ),
        );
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

  /// 优先用「下载/安装该 App 的账号」检查更新；识别不到账号时才跨账号轮询。
  /// `ownerAccountByBundle` 是本机安装时记录的 bundleId → accountId 兜底映射。
  Future<List<UpdateCandidate>> check({
    required List<InstalledApp> apps,
    required List<AccountProfile> accounts,
    required String Function(String accountId) accountDescription,
    void Function(String message)? onLog,
    Map<String, String> ownerAccountByBundle = const <String, String>{},
  }) async {
    final candidates = <UpdateCandidate>[];
    final available = accounts.where((account) => account.storefront != null).toList();
    if (available.isEmpty) return candidates;

    final checkable = apps.where((app) => app.canCheckUpdates).toList();
    for (var index = 0; index < checkable.length; index++) {
      final app = checkable[index];
      final preferred = _preferredAccount(
        app,
        available,
        ownerAccountByBundle[app.bundleId],
      );
      final targets = preferred != null ? <AccountProfile>[preferred] : available;
      final suffix = preferred != null
          ? '（使用安装账号 ${accountDescription(preferred.id)}）'
          : '';
      onLog?.call('检查更新 ${index + 1}/${checkable.length}：${app.name}$suffix');
      for (final account in targets) {
        final info = await lookupVersion(
          appId: app.appId,
          storefront: account.storefront!,
        );
        if (info == null) continue;
        if (isUpdateAvailable(
          latest: info.version,
          installedVersion: app.version,
          buildVersion: app.buildVersion,
          installedAt: app.installedAt,
          releasedAt: info.releaseDate,
        )) {
          candidates.add(UpdateCandidate(
            appId: app.appId,
            bundleId: app.bundleId,
            name: app.name,
            installedVersion: app.version,
            latestVersion: info.version,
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

  /// 从设备 iTunesMetadata 读出的账号或本机安装记录中，匹配已保存的账号档案。
  AccountProfile? _preferredAccount(
    InstalledApp app,
    List<AccountProfile> available,
    String? recordedAccountId,
  ) {
    for (final hint in <String?>[app.ownerAccount, recordedAccountId]) {
      if (hint == null) continue;
      final normalized = hint.trim().toLowerCase();
      if (normalized.isEmpty) continue;
      for (final account in available) {
        if (account.id.toLowerCase() == normalized ||
            account.email?.toLowerCase() == normalized) {
          return account;
        }
      }
    }
    return null;
  }
}
