import 'dart:convert';

/// 主题模式以字符串持久化，避免直接依赖 Flutter 的 ThemeMode 枚举。
enum AppThemeMode { system, light, dark }

extension AppThemeModeX on AppThemeMode {
  String get storageValue => switch (this) {
        AppThemeMode.system => 'system',
        AppThemeMode.light => 'light',
        AppThemeMode.dark => 'dark',
      };

  static AppThemeMode fromStorage(String value) => switch (value) {
        'light' => AppThemeMode.light,
        'dark' => AppThemeMode.dark,
        _ => AppThemeMode.system,
      };
}

class AppSettings {
  String outputDirectory;
  bool includeAppId;
  bool includeMinIos;
  bool includeAccount;
  AppThemeMode themeMode;
  /// 同时进行的下载任务数（1-5），其余任务排队。
  int maxConcurrentDownloads;
  /// 下载完成后自动安装到已连接的手机（优先 USB）。
  bool autoInstallOnComplete;

  AppSettings({
    required this.outputDirectory,
    this.includeAppId = false,
    this.includeMinIos = true,
    this.includeAccount = true,
    this.themeMode = AppThemeMode.system,
    this.maxConcurrentDownloads = 3,
    this.autoInstallOnComplete = true,
  });

  AppSettings copyWith({
    String? outputDirectory,
    bool? includeAppId,
    bool? includeMinIos,
    bool? includeAccount,
    AppThemeMode? themeMode,
    int? maxConcurrentDownloads,
    bool? autoInstallOnComplete,
  }) {
    return AppSettings(
      outputDirectory: outputDirectory ?? this.outputDirectory,
      includeAppId: includeAppId ?? this.includeAppId,
      includeMinIos: includeMinIos ?? this.includeMinIos,
      includeAccount: includeAccount ?? this.includeAccount,
      themeMode: themeMode ?? this.themeMode,
      maxConcurrentDownloads: maxConcurrentDownloads ?? this.maxConcurrentDownloads,
      autoInstallOnComplete: autoInstallOnComplete ?? this.autoInstallOnComplete,
    );
  }

  Map<String, dynamic> toJson() => {
        'outputDirectory': outputDirectory,
        'includeAppID': includeAppId,
        'includeMinIOS': includeMinIos,
        'includeAccount': includeAccount,
        'themeMode': themeMode.storageValue,
        'maxConcurrentDownloads': maxConcurrentDownloads,
        'autoInstallOnComplete': autoInstallOnComplete,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      outputDirectory: (json['outputDirectory'] as String?) ?? '',
      includeAppId: (json['includeAppID'] as bool?) ?? false,
      includeMinIos: (json['includeMinIOS'] as bool?) ?? true,
      includeAccount: (json['includeAccount'] as bool?) ?? true,
      themeMode: AppThemeModeX.fromStorage(
        (json['themeMode'] as String?) ?? 'system',
      ),
      maxConcurrentDownloads: ((json['maxConcurrentDownloads'] as int?) ?? 3)
          .clamp(1, 5)
          .toInt(),
      autoInstallOnComplete:
          (json['autoInstallOnComplete'] as bool?) ?? true,
    );
  }

  String serialize() => jsonEncode(toJson());

  static AppSettings? deserialize(String raw) {
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return AppSettings.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }
}
