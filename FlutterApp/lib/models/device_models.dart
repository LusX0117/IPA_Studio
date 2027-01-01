/// 通过 ideviceinstaller 从手机读出的单个已安装应用。
class InstalledApp {
  final String bundleId;
  /// App Store 的 numeric id（来自 iTunesMetadata 的 itemId），可能为空。
  final String appId;
  final String name;
  /// CFBundleShortVersionString，缺失时回退到 CFBundleVersion。
  final String version;
  /// CFBundleVersion（build 号）。部分 App 的商店版本对应的是这个字段，
  /// 如夸克网盘商店 10.23.5.1100、short 10.23.5、build 10.23.5.1100。
  final String buildVersion;
  /// 从 iTunesMetadata 的 storeCohort 解析出的安装时间，用于比对版本发布时间。
  final DateTime? installedAt;
  /// 从 iTunesMetadata 读出的下载/购买账号（邮箱或数字 DSID，小写）。
  final String? ownerAccount;

  const InstalledApp({
    required this.bundleId,
    required this.appId,
    required this.name,
    required this.version,
    this.buildVersion = '',
    this.installedAt,
    this.ownerAccount,
  });

  bool get canCheckUpdates => appId.isNotEmpty;

  InstalledApp copyWith({
    String? version,
    String? ownerAccount,
  }) =>
      InstalledApp(
        bundleId: bundleId,
        appId: appId,
        name: name,
        version: version ?? this.version,
        buildVersion: buildVersion,
        installedAt: installedAt,
        ownerAccount: ownerAccount ?? this.ownerAccount,
      );

  Map<String, dynamic> toJson() => {
        'bundleId': bundleId,
        'appId': appId,
        'name': name,
        'version': version,
        'buildVersion': buildVersion,
        'installedAt': installedAt?.toIso8601String(),
        'ownerAccount': ownerAccount,
      };

  factory InstalledApp.fromJson(Map<String, dynamic> json) => InstalledApp(
        bundleId: (json['bundleId'] ?? '').toString(),
        appId: (json['appId'] ?? '').toString(),
        name: (json['name'] ?? '').toString(),
        version: (json['version'] ?? '').toString(),
        buildVersion: (json['buildVersion'] ?? '').toString(),
        installedAt: json['installedAt'] is String
            ? DateTime.tryParse(json['installedAt'] as String)
            : null,
        ownerAccount: json['ownerAccount']?.toString(),
      );
}

/// 一台手机在某次读取时的快照，按 UDID 单独保存。
class DeviceSnapshot {
  final String udid;
  final String name;
  final String iosVersion;
  final String connection;
  final DateTime capturedAt;
  final List<InstalledApp> apps;

  const DeviceSnapshot({
    required this.udid,
    required this.name,
    required this.iosVersion,
    required this.connection,
    required this.capturedAt,
    required this.apps,
  });

  Map<String, dynamic> toJson() => {
        'udid': udid,
        'name': name,
        'iosVersion': iosVersion,
        'connection': connection,
        'capturedAt': capturedAt.toIso8601String(),
        'apps': apps.map((app) => app.toJson()).toList(),
      };

  factory DeviceSnapshot.fromJson(Map<String, dynamic> json) {
    final raw = json['capturedAt'];
    return DeviceSnapshot(
      udid: (json['udid'] ?? '').toString(),
      name: (json['name'] ?? '设备').toString(),
      iosVersion: (json['iosVersion'] ?? '').toString(),
      connection: (json['connection'] ?? '').toString(),
      capturedAt: raw is String ? DateTime.tryParse(raw) ?? DateTime.now() : DateTime.now(),
      apps: ((json['apps'] as List?) ?? const [])
          .whereType<Map>()
          .map((item) => InstalledApp.fromJson(item.cast<String, dynamic>()))
          .toList(),
    );
  }
}

/// 更新检查的结果：某个已安装应用在某账号区服下找到的更新版本。
class UpdateCandidate {
  final String appId;
  final String bundleId;
  final String name;
  final String installedVersion;
  final String latestVersion;
  /// 命中该更新的账号 id（邮箱小写）。
  final String accountId;
  final String accountDescription;
  final String storefront;
  bool selected;

  UpdateCandidate({
    required this.appId,
    required this.bundleId,
    required this.name,
    required this.installedVersion,
    required this.latestVersion,
    required this.accountId,
    required this.accountDescription,
    required this.storefront,
    this.selected = true,
  });

  String get storefrontLabel => storefront.isEmpty ? '未知区服' : storefront.toUpperCase();
}
