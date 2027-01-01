import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/account_info.dart';
import '../models/account_profile.dart';
import '../models/app_settings.dart';
import '../models/device_models.dart';
import '../models/download_task.dart';
import '../models/ipa_file.dart';
import '../models/store_app.dart';
import '../models/version_option.dart';
import '../services/account_store.dart';
import '../services/app_catalog.dart';
import '../services/dependency_checker.dart';
import '../services/device_client.dart';
import '../services/device_store.dart';
import '../services/download_speed_meter.dart';
import '../services/formatting.dart';
import '../services/installed_account_store.dart';
import '../services/installed_version_store.dart';
import '../services/ipa_reader.dart';
import '../services/ipatool_client.dart';
import '../services/ipatool_locator.dart';
import '../services/platform_helper.dart';
import '../services/secure_store.dart';
import '../services/system_proxy.dart';
import '../services/update_checker.dart';
import 'app_state_devices.dart';

class AppState extends ChangeNotifier {
  static const _settingsKey = 'ipa.settings';
  static const _depsCheckedKey = 'ipa.dependencies.checked';
  static const _maxLogLines = 200;
  static const _maxVersionCount = 20;
  static const _maxConcurrentMetadataRequests = 4;

  final IpatoolLocator _locator;
  final SecureStore _secureStore;
  final SystemProxy _systemProxy;
  final AppCatalog _catalog;
  final IpaReader _ipaReader;
  final PlatformHelper _platform;
  final DeviceClient _deviceClient;
  final DeviceStore _deviceStore;
  final UpdateChecker _updateChecker;
  final InstalledVersionStore _installedVersionStore;
  final InstalledAccountStore _installedAccountStore;
  DependencyChecker? _dependencyChecker;

  AppState({
    IpatoolLocator? locator,
    SecureStore? secureStore,
    SystemProxy? systemProxy,
    AppCatalog? catalog,
    IpaReader? ipaReader,
    PlatformHelper? platform,
    DeviceClient? deviceClient,
    DeviceStore? deviceStore,
    UpdateChecker? updateChecker,
    InstalledVersionStore? installedVersionStore,
    InstalledAccountStore? installedAccountStore,
  })  : _locator = locator ?? const IpatoolLocator(),
        _secureStore = secureStore ?? const SecureStore(),
        _systemProxy = systemProxy ?? const SystemProxy(),
        _catalog = catalog ?? const AppCatalog(),
        _ipaReader = ipaReader ?? const IpaReader(),
        _platform = platform ?? const PlatformHelper(),
        _deviceClient = deviceClient ?? const DeviceClient(),
        _deviceStore = deviceStore ?? const DeviceStore(),
        _updateChecker = updateChecker ?? UpdateChecker(),
        _installedVersionStore = installedVersionStore ?? const InstalledVersionStore(),
        _installedAccountStore = installedAccountStore ?? const InstalledAccountStore(),
        settings = AppSettings(outputDirectory: '') {
    _sizeCache = <int, int>{};
  }

  AccountInfo? account;
  /// 所有已保存的账号档案（多账号）。
  List<AccountProfile> accounts = [];
  /// 当前激活账号 id（邮箱小写）。
  String? activeAccountId;
  bool isCheckingAuth = true;
  bool showLogin = false;
  bool showAccountManager = false;
  bool twoFactorRequired = false;

  String? _pendingEmail;
  String? _pendingPassword;
  String? _pendingPassphrase;
  bool _pendingRemember = false;
  String? _pendingHome;
  String? _pendingHomeFolder;

  String searchText = '';
  List<StoreApp> results = [];
  Set<int> selectedIds = <int>{};
  StoreApp? versionApp;
  List<VersionOption> versions = [];
  bool isLoadingVersions = false;

  List<DownloadTask> downloadTasks = [];
  String? activeTaskId;
  IpaFile? completedFile;

  bool isBusy = false;
  String busyTitle = '';
  List<String> logs = [];
  List<IpaFile> localFiles = [];

  // MARK: - 设备与更新
  /// 已保存的设备快照（按 UDID 分别保存）。
  List<DeviceSnapshot> deviceSnapshots = [];
  /// 当前正在查看的设备快照。
  DeviceSnapshot? selectedDevice;
  /// 当前扫描到的连接中设备。
  List<ConnectedDevice> connectedDevices = [];
  bool isReadingDevice = false;
  bool isCheckingUpdates = false;
  List<UpdateCandidate> updateCandidates = [];
  Set<String> selectedUpdateIds = <String>{};
  String updateCheckProgress = '';
  /// 每台设备已通过本应用安装的 App 对应的商店版本：{udid: {bundleId: 商店版本}}。
  Map<String, Map<String, String>> installedStoreVersions = {};
  /// 每台设备上通过本应用安装的 App 对应的下载账号：`{udid: {bundleId: accountId}}`。
  Map<String, Map<String, String>> installedAccounts = {};

  // Windows 依赖状态
  /// 依赖检测结果，null 表示尚未检测。
  DependencyStatus? dependencyStatus;
  /// 是否检测过（用 SharedPreferences 记录，仅首次启动自动弹窗）。
  bool get dependenciesChecked => _dependenciesChecked;
  bool _dependenciesChecked = false;
  /// 首次启动发现缺依赖时置 true，用于触发引导弹窗。
  bool showDependencySetup = false;

  // 有线安装状态（安装串行执行，状态同时记录在各自任务上）
  bool isInstalling = false;
  String installStatus = '';
  String? installDeviceName;
  int installPercent = 0;
  String? activeInstallTaskId;
  bool installQueueRunning = false;
  /// 下载失败时可用于切换下载账号重试的任务。
  String? retryAccountTaskId;
  String retryAccountReason = '';

  AppSettings settings;
  String? errorMessage;
  String? enginePath;

  IpatoolClient? _client;
  /// 并发下载：每个任务独立进程句柄与进度定时器，避免互相覆盖。
  final Map<String, ProcessHandle> _processes = <String, ProcessHandle>{};
  final Map<String, Timer> _progressTimers = <String, Timer>{};
  final Set<String> _runningTaskIds = <String>{};
  final Set<String> _cancelledTaskIds = <String>{};
  late Map<int, int> _sizeCache;

  int get maxConcurrentDownloads => settings.maxConcurrentDownloads;
  int get runningDownloadCount =>
      downloadTasks.where((task) => task.status == DownloadStatus.downloading).length;
  int get queuedDownloadCount =>
      downloadTasks.where((task) => task.status == DownloadStatus.queued).length;

  String get missingEngineMessage =>
      '未找到下载引擎 ${IpatoolLocator.executableName}。请重新构建应用，或设置环境变量 IPATOOL_PATH 指向可执行文件。';

  DownloadTask? get activeTask {
    if (activeTaskId == null) return null;
    for (final task in downloadTasks) {
      if (task.id == activeTaskId) return task;
    }
    return null;
  }

  // MARK: - 多账号

  AccountProfile? get activeProfile {
    if (activeAccountId == null) return null;
    for (final profile in accounts) {
      if (profile.id == activeAccountId) return profile;
    }
    return null;
  }

  AccountProfile? _profileById(String id) {
    for (final profile in accounts) {
      if (profile.id == id) return profile;
    }
    return null;
  }

  /// 当前账号独立 HOME 路径；尚未登录时为 null（用真实 HOME）。
  String? get activeHome => activeProfile?.homeFolder != null
      ? _homePathFor(activeProfile!.homeFolder)
      : null;
  String? _homePathFor(String folder) => _homePathCache[folder];
  final Map<String, String> _homePathCache = {};

  Future<String?> get activePassphrase async {
    final profile = activeProfile;
    if (profile == null) return null;
    return AccountStore.loadPassphrase(profile.id);
  }

  Future<String?> passphraseFor(String? accountId) async {
    if (accountId == null) return null;
    return AccountStore.loadPassphrase(accountId);
  }

  List<String> get availableRegions {
    final set = <String>{};
    for (final profile in accounts) {
      if (profile.storefront != null) set.add(profile.storefront!);
    }
    final list = set.toList()..sort();
    return list;
  }

  String get engineDescription {
    if (enginePath == null) return '未找到 ${IpatoolLocator.executableName}';
    return 'ipatool-cpp 1.3.7 · ${Platform.isWindows ? 'Windows x64' : 'Apple Silicon'}';
  }

  // 供 AppStateDevices extension 访问（Dart extension 跨文件无法访问私有成员）。
  DeviceClient get devices => _deviceClient;
  DeviceStore get deviceStorage => _deviceStore;
  UpdateChecker get checker => _updateChecker;
  InstalledVersionStore get installedVersionStorage => _installedVersionStore;
  InstalledAccountStore get installedAccountStorage => _installedAccountStore;
  DependencyChecker? get dependencyChecker => _dependencyChecker;
  AccountProfile? profileFor(String? id) =>
      id == null ? null : _profileById(id);
  String? homeForFolder(String folder) => _homePathFor(folder);

  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _dependenciesChecked = prefs.getBool(_depsCheckedKey) ?? false;
      final raw = prefs.getString(_settingsKey);
      final loaded = raw == null ? null : AppSettings.deserialize(raw);
      settings = loaded ?? await _defaultSettings();
      if (settings.outputDirectory.isEmpty) {
        settings = settings.copyWith(
          outputDirectory: (await _defaultSettings()).outputDirectory,
        );
      }

      enginePath = await _locator.prepare();
      if (enginePath != null) {
        _client = IpatoolClient(executable: enginePath!);
      } else {
        errorMessage = missingEngineMessage;
      }

      // 加载多账号档案并预计算各账号 HOME 路径。
      accounts = await AccountStore.load();
      for (final profile in accounts) {
        _homePathCache[profile.homeFolder] =
            (await AccountStore.homeFor(profile)).path;
      }
      activeAccountId ??= await AccountStore.loadActiveID();
      activeAccountId ??= accounts.isEmpty ? null : accounts.first.id;

      await _migrateLegacyAccountIfNeeded();
      await checkAuth();
      refreshLocalFiles(notify: false);
      await loadDeviceSnapshots();
      installedStoreVersions = await _installedVersionStore.load();
      installedAccounts = await _installedAccountStore.load();
      _dependencyChecker = DependencyChecker(
        devices: _deviceClient,
        enginePath: enginePath,
      );
      await refreshDependencyStatus(showFirstRunPrompt: true);
    } catch (error) {
      errorMessage = '初始化失败：$error';
      isCheckingAuth = false;
    }
    notifyListeners();
  }

  Future<AppSettings> _defaultSettings() async {
    Directory? directory;
    try {
      directory = await getDownloadsDirectory();
    } catch (_) {
      directory = null;
    }
    directory ??= await getApplicationSupportDirectory();
    return AppSettings(
      outputDirectory: '${directory.path}${Platform.pathSeparator}IPA Studio',
    );
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, settings.serialize());
  }

  /// 重新检测 Windows 依赖。首次运行且缺依赖时弹出引导。
  Future<DependencyStatus?> refreshDependencyStatus({
    bool showFirstRunPrompt = false,
  }) async {
    final checker = _dependencyChecker;
    if (checker == null) return null;
    dependencyStatus = await checker.check();
    if (showFirstRunPrompt && !_dependenciesChecked) {
      _dependenciesChecked = true;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_depsCheckedKey, true);
      if (!dependencyStatus!.allReady) showDependencySetup = true;
    }
    notifyListeners();
    return dependencyStatus;
  }

  void dismissDependencySetup() {
    showDependencySetup = false;
    notifyListeners();
  }

  Future<void> openDependencyGuide() async {
    await _dependencyChecker?.openInstallGuide();
  }

  void appendLog(String message) {
    logs.add('[${formatTime(DateTime.now())}] $message');
    if (logs.length > _maxLogLines) {
      logs.removeRange(0, logs.length - _maxLogLines);
    }
    notifyListeners();
  }

  Future<void> copyLogs() async {
    if (logs.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: logs.join('\n')));
  }

  void clearError() {
    errorMessage = null;
    notifyListeners();
  }

  void setBusy(bool value, [String title = '']) {
    isBusy = value;
    busyTitle = title;
    notifyListeners();
  }

  // MARK: - 账号

  Future<void> checkAuth() async {
    isCheckingAuth = true;
    notifyListeners();
    final client = _client;
    if (client == null) {
      account = null;
      isCheckingAuth = false;
      errorMessage = missingEngineMessage;
      notifyListeners();
      return;
    }
    try {
      final result = await client.authInfo(
        home: activeHome,
        passphrase: await activePassphrase,
      );
      final info = client.decodeMap(result, AccountInfo.fromJson);
      account = info != null && info.success ? info : null;
      if (account != null) {
        await _enrichActiveProfile(info!);
      }
    } catch (error) {
      account = null;
      appendLog('检查登录状态失败：$error');
    }
    isCheckingAuth = false;
    notifyListeners();
  }

  /// 用真实登录结果补全当前账号档案的邮箱/名称/区服。
  Future<void> _enrichActiveProfile(AccountInfo info) async {
    final profile = activeProfile;
    if (profile == null) return;
    final updated = AccountProfile(
      id: profile.id,
      email: profile.email ?? info.email,
      name: profile.name ?? info.name,
      storefront: info.storefront ?? profile.storefront,
      homeFolder: profile.homeFolder,
      addedAt: profile.addedAt,
    );
    if (updated.email == profile.email &&
        updated.name == profile.name &&
        updated.storefront == profile.storefront) {
      return;
    }
    _updateProfile(updated);
    await AccountStore.save(accounts);
  }

  /// 兼容旧版本：把真实 HOME 已登录的账号收编为第一个档案。
  Future<void> _migrateLegacyAccountIfNeeded() async {
    if (accounts.isNotEmpty || _client == null) return;
    final result = await _client!.authInfo(home: null, passphrase: null);
    final info = _client!.decodeMap(result, AccountInfo.fromJson);
    final email = info?.email;
    if (info == null || !info.success || email == null || email.isEmpty) return;

    final id = email.toLowerCase();
    final folder = await AccountStore.availableHomeFolder(id);
    final profile = AccountProfile(
      id: id,
      email: email,
      name: info.name,
      storefront: info.storefront,
      homeFolder: folder,
      addedAt: DateTime.now(),
    );
    await AccountStore.copyLegacyState(profile);
    _homePathCache[folder] = (await AccountStore.homeFor(profile)).path;
    accounts = [profile];
    await AccountStore.save(accounts);
    activeAccountId = id;
    await AccountStore.saveActiveID(id);
    appendLog('已导入此前登录的账号：$email');
  }

  /// 第一轮登录不传验证码；ipatool 报告需要双重认证时再弹窗询问。
  Future<void> login({
    required String email,
    required String password,
    required String passphrase,
    required bool remember,
  }) async {
    final normalizedEmail = email.trim();
    if (normalizedEmail.isEmpty || password.isEmpty) {
      errorMessage = '请填写邮箱和密码。';
      notifyListeners();
      return;
    }
    _pendingEmail = normalizedEmail;
    _pendingPassword = password;
    _pendingPassphrase = passphrase;
    _pendingRemember = remember;
    final id = normalizedEmail.toLowerCase();
    final existing = _profileById(id);
    final folder = existing?.homeFolder ?? await AccountStore.availableHomeFolder(id);
    _pendingHomeFolder = folder;
    _pendingHome = (await AccountStore.homeForFolder(folder)).path;
    _homePathCache[folder] = _pendingHome!;
    await _performLogin(code: '');
  }

  Future<void> submitTwoFactor(String code) async {
    if (code.trim().isEmpty) {
      errorMessage = '请输入双重认证验证码。';
      notifyListeners();
      return;
    }
    await _performLogin(code: code.trim());
  }

  void cancelTwoFactor() {
    twoFactorRequired = false;
    errorMessage = null;
    _clearPendingCredentials();
    notifyListeners();
  }

  void _clearPendingCredentials() {
    _pendingEmail = null;
    _pendingPassword = null;
    _pendingPassphrase = null;
    _pendingRemember = false;
    _pendingHome = null;
    _pendingHomeFolder = null;
  }

  Future<void> _performLogin({required String code}) async {
    final client = _client;
    final email = _pendingEmail;
    final password = _pendingPassword;
    final passphrase = _pendingPassphrase ?? '';
    final remember = _pendingRemember;

    if (client == null) {
      errorMessage = missingEngineMessage;
      notifyListeners();
      return;
    }
    if (email == null || password == null) {
      errorMessage = '登录信息已失效，请重新登录。';
      twoFactorRequired = false;
      notifyListeners();
      return;
    }

    setBusy(true, code.isEmpty ? '正在登录 Apple 账号…' : '正在验证双重认证…');
    try {
      final result = await client.login(
        email: email,
        password: password,
        code: code,
        passphrase: passphrase,
        home: _pendingHome,
      );
      if (result.exitCode == 0) {
        // 读取账号区服。
        String? storefront;
        final infoResult = await client.authInfo(home: _pendingHome, passphrase: passphrase);
        final info = client.decodeMap(infoResult, AccountInfo.fromJson);
        storefront = info?.storefront;

        final id = email.toLowerCase();
        final existing = _profileById(id);
        final profile = AccountProfile(
          id: id,
          email: email,
          name: existing?.name,
          storefront: storefront ?? existing?.storefront,
          homeFolder: _pendingHomeFolder ?? existing?.homeFolder ?? id,
          addedAt: existing?.addedAt ?? DateTime.now(),
        );
        // 仅当用户勾选「记住口令」时才写入本机凭据存储。
        if (remember && passphrase.isNotEmpty) {
          await AccountStore.savePassphrase(id, passphrase);
        }
        _upsertProfile(profile);
        await AccountStore.save(accounts);
        activeAccountId = id;
        await AccountStore.saveActiveID(id);
        appendLog('已添加账号：$email（${profile.regionLabel} 区）');
        showLogin = false;
        twoFactorRequired = false;
        _clearPendingCredentials();
        await checkAuth();
        refreshLocalFiles(notify: false);
      } else if (code.isEmpty && IpatoolClient.needsTwoFactor(result)) {
        twoFactorRequired = true;
        showLogin = false;
        errorMessage = null;
        appendLog('账号需要双重认证，请输入验证码。');
      } else {
        final detail = client.errorMessage(result);
        errorMessage = '登录失败：$detail';
        appendLog('登录失败：$detail');
      }
    } catch (error) {
      errorMessage = '登录失败：$error';
      appendLog('登录失败：$error');
    }
    setBusy(false);
  }

  // MARK: - 账号切换 / 删除

  Future<void> switchAccount(String id) async {
    if (id == activeAccountId || !accounts.any((p) => p.id == id)) return;
    activeAccountId = id;
    errorMessage = null;
    await AccountStore.saveActiveID(id);
    final name = accounts.firstWhere((p) => p.id == id).displayName;
    appendLog('已切换到账号：$name');
    await checkAuth();
    refreshLocalFiles(notify: false);
    notifyListeners();
  }

  Future<void> deleteAccount(String id) async {
    final index = accounts.indexWhere((p) => p.id == id);
    if (index < 0) return;
    final profile = accounts[index];

    // 该账号绑定的未完成任务无法继续，先终止并标注原因，避免排队到执行时
    // 因 HOME 被删除而报出含糊的失败。
    for (final task in downloadTasks) {
      if (task.accountId != id || !task.isActive) continue;
      if (task.status == DownloadStatus.downloading) {
        _cancelledTaskIds.add(task.id);
        _processes[task.id]?.kill();
        _progressTimers[task.id]?.cancel();
        _progressTimers.remove(task.id);
        _processes.remove(task.id);
        _runningTaskIds.remove(task.id);
      }
      task.status = DownloadStatus.failed;
      task.message = '账号已删除，任务已终止';
      task.finishedAt = DateTime.now();
      appendLog('账号已删除，终止任务：${task.app.name}');
    }

    accounts.removeAt(index);
    await AccountStore.save(accounts);
    await AccountStore.deletePassphrase(id);
    await AccountStore.removeHome(profile);
    _homePathCache.remove(profile.homeFolder);
    appendLog('已删除账号：${profile.displayName}');
    if (activeAccountId == id) {
      activeAccountId = accounts.isEmpty ? null : accounts.first.id;
      await AccountStore.saveActiveID(activeAccountId);
      await checkAuth();
      refreshLocalFiles(notify: false);
    }
    notifyListeners();
    _processQueue();
  }

  Future<void> logout() async {
    final client = _client;
    if (client == null) {
      errorMessage = missingEngineMessage;
      notifyListeners();
      return;
    }
    try {
      final result = await client.logout(
        home: activeHome,
        passphrase: await activePassphrase,
      );
      if (result.exitCode == 0) {
        appendLog('已退出当前账号凭据。');
        await checkAuth();
      } else {
        errorMessage = '退出失败：${client.errorMessage(result)}';
        notifyListeners();
      }
    } catch (error) {
      errorMessage = '退出失败：$error';
      notifyListeners();
    }
  }

  void _updateProfile(AccountProfile profile) {
    final index = accounts.indexWhere((p) => p.id == profile.id);
    if (index >= 0) accounts[index] = profile;
  }

  void _upsertProfile(AccountProfile profile) {
    accounts.removeWhere((p) => p.id == profile.id);
    accounts.add(profile);
    accounts.sort((a, b) => a.addedAt.compareTo(b.addedAt));
  }

  // MARK: - 搜索与版本

  Future<void> search() async {
    final term = searchText.trim();
    if (term.isEmpty) return;
    final client = _client;
    if (client == null) {
      errorMessage = missingEngineMessage;
      notifyListeners();
      return;
    }

    setBusy(true, '正在搜索 App Store…');
    final found = <StoreApp>[];
    try {
      final components = term
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      final ids = components
          .map(StoreApp.extractAppId)
          .where((id) => id != null)
          .cast<int>()
          .toList();

      if (ids.isNotEmpty && ids.length == components.length) {
        for (final id in ids) {
          found.add(
            StoreApp(
              appId: id,
              name: 'App ID $id',
              bundleId: '',
              version: StoreApp.placeholderVersion,
            ),
          );
        }
        appendLog('识别到 ${found.length} 个 App ID，跳过搜索。');
      } else {
        final result = await client.search(
          term,
          home: activeHome,
          passphrase: await activePassphrase,
        );
        final response = client.decodeMap(result, SearchResponse.fromJson);
        if (response != null) {
          found.addAll(response.apps);
          appendLog('搜索「$term」，找到 ${found.length} 个结果。');
        } else {
          final detail = client.errorMessage(result);
          appendLog('搜索失败：$detail');
          errorMessage = '搜索失败：$detail';
        }
      }
    } catch (error) {
      errorMessage = '搜索失败：$error';
      appendLog('搜索失败：$error');
    }

    found.addAll(await _catalog.search(term));
    final seen = <int>{};
    results = found.where((app) => seen.add(app.appId)).toList();
    selectedIds.clear();
    setBusy(false);
  }

  void toggleSelection(int appId, bool selected) {
    if (selected) {
      selectedIds.add(appId);
    } else {
      selectedIds.remove(appId);
    }
    notifyListeners();
  }

  void clearSelection() {
    selectedIds.clear();
    notifyListeners();
  }

  Future<void> loadVersions(StoreApp app) async {
    final client = _client;
    if (client == null) {
      errorMessage = missingEngineMessage;
      notifyListeners();
      return;
    }

    versionApp = app;
    isLoadingVersions = true;
    versions = [];
    notifyListeners();

    try {
      final result = await client.listVersions(
        app.appId,
        home: activeHome,
        passphrase: await activePassphrase,
      );
      final list = client.decodeMap(result, VersionListResponse.fromJson);
      if (list == null) {
        errorMessage = '获取版本列表失败：${client.errorMessage(result)}';
      } else {
        final ids = list.externalVersionIdentifiers
            .take(_maxVersionCount)
            .toList();
        versions = await _loadVersionMetadata(
          appId: app.appId,
          identifiers: ids,
          client: client,
          home: activeHome,
          passphrase: await activePassphrase,
        );
        versions.sort((a, b) => b.releaseDate.compareTo(a.releaseDate));
        appendLog('已加载 ${versions.length} 个版本（${app.name}）。');
      }
    } catch (error) {
      errorMessage = '获取版本列表失败：$error';
    }

    isLoadingVersions = false;
    notifyListeners();
  }

  Future<List<VersionOption>> _loadVersionMetadata({
    required int appId,
    required List<String> identifiers,
    required IpatoolClient client,
    String? home,
    String? passphrase,
  }) async {
    final collected = <VersionOption>[];
    for (var i = 0;
        i < identifiers.length;
        i += _maxConcurrentMetadataRequests) {
      final chunk = identifiers.skip(i).take(_maxConcurrentMetadataRequests);
      final batch = await Future.wait(chunk.map((identifier) async {
        try {
          final result = await client.versionMetadata(
            appId: appId,
            externalVersionId: identifier,
            home: home,
            passphrase: passphrase,
          );
          final version = client.decodeMap(result, VersionOption.fromJson);
          if (version != null && version.externalVersionId.isNotEmpty) {
            return version;
          }
        } catch (_) {
          // 单个版本读取失败时使用占位项。
        }
        return VersionOption.placeholder(identifier);
      }));
      collected.addAll(batch);
    }
    return collected;
  }

  // MARK: - 下载队列

  void startDownload({
    required StoreApp app,
    VersionOption? version,
    String? accountId,
  }) {
    // 入队时快照账号，排队期间切换账号不影响该任务。
    downloadTasks.add(DownloadTask(
      app: app,
      version: version,
      accountId: accountId ?? activeAccountId,
    ));
    appendLog('已加入下载任务：${app.name}');
    _processQueue();
  }

  void startDownloadSelected() {
    final apps = results.where((app) => selectedIds.contains(app.appId));
    if (apps.isEmpty) return;
    for (final app in apps) {
      downloadTasks.add(DownloadTask(app: app, accountId: activeAccountId));
    }
    selectedIds.clear();
    appendLog('已加入 ${apps.length} 个下载任务。');
    _processQueue();
  }

  void cancelDownload([String? id]) {
    final target = id ?? activeTaskId;
    if (target == null) return;
    DownloadTask? task;
    for (final item in downloadTasks) {
      if (item.id == target) {
        task = item;
        break;
      }
    }
    if (task == null || !task.isActive) return;

    _cancelledTaskIds.add(target);
    _processes[target]?.kill();
    task.status = DownloadStatus.cancelled;
    task.message = '已取消';
    task.finishedAt = DateTime.now();
    if (activeTaskId == target) activeTaskId = null;
    notifyListeners();
    appendLog('已取消下载：${task.app.name}');
    _processQueue();
  }

  /// 重新入队失败或已取消的任务。
  void retryDownload(String id) {
    for (final task in downloadTasks) {
      if (task.id != id || task.isActive) continue;
      task.status = DownloadStatus.queued;
      task.message = '等待重试';
      task.bytesWritten = 0;
      task.totalBytes = null;
      task.reportedPercent = null;
      task.speed = 0;
      task.outputPath = null;
      task.finishedAt = null;
      appendLog('重新排队：${task.app.name}');
      break;
    }
    notifyListeners();
    _processQueue();
  }

  /// 下载失败后改用另一个账号重新入队。
  void retryDownloadWithAccount(String taskId, String accountId) {
    final index = downloadTasks.indexWhere((task) => task.id == taskId);
    if (index < 0) return;
    final old = downloadTasks[index];
    downloadTasks[index] = DownloadTask(
      app: old.app,
      version: old.version,
      accountId: accountId,
    );
    appendLog('改用账号 $accountId 重新下载：${old.app.name}');
    retryAccountTaskId = null;
    retryAccountReason = '';
    notifyListeners();
    _processQueue();
  }

  /// 从列表移除任务；正在下载的任务会先被取消。
  void removeDownload(String id) => removeDownloads([id]);

  /// 批量移除任务记录（不会删除磁盘上的 IPA 文件）。
  void removeDownloads(Iterable<String> ids) {
    final targets = ids.toSet();
    if (targets.isEmpty) return;
    for (final task in downloadTasks) {
      if (targets.contains(task.id) && task.isActive) {
        _cancelledTaskIds.add(task.id);
        _processes[task.id]?.kill();
      }
    }
    downloadTasks.removeWhere((task) => targets.contains(task.id));
    if (activeTaskId != null && targets.contains(activeTaskId)) {
      activeTaskId = null;
    }
    notifyListeners();
    _processQueue();
  }

  void clearFinishedDownloads() {
    downloadTasks.removeWhere((task) =>
        task.isFinished && task.installStatus == InstallStatus.none);
    notifyListeners();
  }

  Future<void> setMaxConcurrentDownloads(int value) async {
    final clamped = value.clamp(1, 5).toInt();
    if (settings.maxConcurrentDownloads == clamped) return;
    settings = settings.copyWith(maxConcurrentDownloads: clamped);
    await _saveSettings();
    notifyListeners();
    _processQueue();
  }

  /// 调度器：只要运行中的任务少于上限，就继续从队列取任务启动。
  void _processQueue() {
    while (_runningTaskIds.length < settings.maxConcurrentDownloads) {
      DownloadTask? next;
      for (final task in downloadTasks) {
        if (task.status == DownloadStatus.queued &&
            !_runningTaskIds.contains(task.id)) {
          next = task;
          break;
        }
      }
      if (next == null) break;
      _runningTaskIds.add(next.id);
      unawaited(_runTask(next));
    }
  }

  void _failTask(DownloadTask task, String message) {
    task.status = DownloadStatus.failed;
    task.message = message;
    task.finishedAt = DateTime.now();
    errorMessage = '下载失败：$message';
    appendLog('下载失败：$message');
    final lower = message.toLowerCase();
    if (lower.contains('purchas') ||
        lower.contains('not bought') ||
        lower.contains('not available') ||
        lower.contains('unauthor') ||
        lower.contains('forbidden') ||
        lower.contains('403') ||
        message.contains('未购买') ||
        message.contains('无法下载') ||
        message.contains('地区')) {
      retryAccountTaskId = task.id;
      retryAccountReason = message;
    }
    notifyListeners();
  }

  Future<void> _runTask(DownloadTask task) async {
    final client = _client;
    if (client == null) {
      _failTask(task, missingEngineMessage);
      _runningTaskIds.remove(task.id);
      notifyListeners();
      _processQueue();
      return;
    }

    activeTaskId = task.id;
    task.status = DownloadStatus.downloading;
    task.message = '准备中…';
    notifyListeners();

    try {
      final expected = await _expectedSize(
        task.app.appId,
        profileFor(task.accountId ?? '')?.storefront,
      );
      if (expected != null) task.totalBytes = expected;

      final directory = Directory(settings.outputDirectory);
      if (!directory.existsSync()) {
        await directory.create(recursive: true);
      }

      final safeName = sanitizeFileName(task.app.name);
      final versionLabel = sanitizeFileName(task.versionLabel);
      // 并发任务用各自 id 作为临时文件前缀，避免互相清理/覆盖。
      final temporaryName =
          '${safeName}_${versionLabel}_${task.id}.download.ipa';
      _removeTempFiles(directory, temporaryName);
      final temporaryPath =
          '${directory.path}${Platform.pathSeparator}$temporaryName';

      final meter = DownloadSpeedMeter(
        totalBytes: expected,
        onUpdate: (speed, bytes) {
          var changed = false;
          if (task.speed != speed) {
            task.speed = speed;
            changed = true;
          }
          if (bytes != null && task.bytesWritten != bytes) {
            task.bytesWritten = bytes;
            changed = true;
          }
          if (changed) notifyListeners();
        },
      );
      final timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (task.status != DownloadStatus.downloading) return;
        meter.tick(DateTime.now());
      });
      _progressTimers[task.id] = timer;

      appendLog('开始下载：${task.app.name}（ID ${task.app.appId}）');
      task.message = '正在连接 App Store…';
      notifyListeners();

      final result = await client.download(
        appId: task.app.appId,
        version: task.version,
        outputPath: temporaryPath,
        home: homeForAccount(task.accountId),
        passphrase: await passphraseFor(task.accountId),
        onStart: (process) {
          if (task.status == DownloadStatus.downloading) {
            _processes[task.id] = process;
          } else {
            process.kill();
          }
        },
        onProgress: (percent) {
          meter.record(percent, DateTime.now());
          if (task.reportedPercent != percent) {
            task.reportedPercent = percent;
            notifyListeners();
          }
        },
      );

      if (_cancelledTaskIds.remove(task.id) ||
          task.status == DownloadStatus.cancelled) {
        _removeTempFiles(directory, temporaryName);
        task.status = DownloadStatus.cancelled;
        task.message = '已取消';
        task.finishedAt = DateTime.now();
        appendLog('下载已取消：${task.app.name}');
        return;
      }

      final outputFile = File(temporaryPath);
      if (result.exitCode != 0 || !outputFile.existsSync()) {
        _removeTempFiles(directory, temporaryName);
        _failTask(task, client.errorMessage(result));
        return;
      }

      final finalPath = _finalizeDownload(
        directory: directory,
        temporaryPath: temporaryPath,
        task: task,
        safeName: safeName,
        versionLabel: versionLabel,
      );
      if (finalPath == null) return;

      final file = IpaFile(finalPath);
      task.status = DownloadStatus.completed;
      task.bytesWritten = file.byteSize;
      task.message = '已完成';
      task.outputPath = finalPath;
      task.finishedAt = DateTime.now();
      appendLog('已保存：${file.name}');
      refreshLocalFiles(notify: false);
      notifyListeners();
      unawaited(autoInstallAfterDownload(task));
    } catch (error) {
      _failTask(task, '$error');
    } finally {
      _progressTimers.remove(task.id)?.cancel();
      _processes.remove(task.id);
      _runningTaskIds.remove(task.id);
      if (activeTaskId == task.id) activeTaskId = null;
      notifyListeners();
      _processQueue();
    }
  }

  Future<int?> _expectedSize(int appId, [String? storefront]) async {
    final cached = _sizeCache[appId];
    if (cached != null) return cached;
    try {
      final country = (storefront ?? account?.storefront ?? 'US').toLowerCase();
      final uri = Uri.parse(
        'https://itunes.apple.com/lookup?id=$appId&country=$country',
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final results = decoded['results'];
      if (results is List && results.isNotEmpty) {
        final first = results.first as Map<String, dynamic>;
        final raw = first['fileSizeBytes'];
        final size = raw is int
            ? raw
            : raw is String
                ? int.tryParse(raw)
                : null;
        if (size != null) _sizeCache[appId] = size;
        return size;
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  void _removeTempFiles(Directory directory, String prefix) {
    try {
      for (final entity in directory.listSync()) {
        final name = entity.path.split(Platform.pathSeparator).last;
        if (name.startsWith(prefix)) entity.delete(recursive: true);
      }
    } catch (_) {
      // 忽略清理失败。
    }
  }

  String? _finalizeDownload({
    required Directory directory,
    required String temporaryPath,
    required DownloadTask task,
    required String safeName,
    required String versionLabel,
  }) {
    final metadata = _ipaReader.read(temporaryPath);
    final minOs = metadata?.minOs ??
        task.version?.minimumOsVersion ??
        'NA';
    final platform = metadata?.platform ?? 'iOS';

    final parts = <String>[safeName];
    if (settings.includeAppId) parts.add('id${task.app.appId}');
    parts.add(versionLabel);
    if (settings.includeMinIos) {
      parts.add(platform);
      parts.add('$minOs+');
    }
    final taskEmail = profileFor(task.accountId)?.email;
    if (settings.includeAccount && taskEmail != null) {
      parts.add(sanitizeFileName(taskEmail!));
    }

    final fileName = '${parts.join('_').replaceAll(' ', '_')}.ipa';
    final finalPath =
        '${directory.path}${Platform.pathSeparator}$fileName';
    try {
      final output = File(finalPath);
      if (output.existsSync()) output.deleteSync();
      File(temporaryPath).renameSync(finalPath);
      return finalPath;
    } catch (error) {
      errorMessage = '保存 IPA 失败：$error';
      appendLog('保存 IPA 失败：$error');
      return null;
    }
  }

  void clearCompletedFile() {
    completedFile = null;
    notifyListeners();
  }

  // MARK: - 本地文件与设置

  void refreshLocalFiles({bool notify = true}) {
    final directory = Directory(settings.outputDirectory);
    if (!directory.existsSync()) {
      localFiles = [];
    } else {
      localFiles = directory
          .listSync()
          .whereType<File>()
          .where(
            (file) => file.path.toLowerCase().endsWith('.ipa'),
          )
          .map((file) => IpaFile(file.path))
          .toList()
        ..sort((a, b) => b.name.compareTo(a.name));
    }
    if (notify) notifyListeners();
  }

  /// Windows 无 AirDrop/系统分享面板，界面据此切换为本地文件操作。
  bool get supportsShareSheet => _platform.supportsShareSheet;

  Future<void> openDownloadsFolder() async {
    await _platform.openDirectory(settings.outputDirectory);
  }

  Future<void> revealInFileManager(IpaFile file) async {
    await _platform.revealFile(file.path);
  }

  Future<void> openFile(IpaFile file) async {
    try {
      await _platform.openFile(file.path);
      appendLog('已打开文件：${file.name}');
    } catch (error) {
      errorMessage = '打开文件失败：$error';
      notifyListeners();
    }
  }

  Future<void> copyPath(IpaFile file) async {
    try {
      await _platform.copyPath(file.path);
      appendLog('已复制路径：${file.path}');
    } catch (error) {
      errorMessage = '复制路径失败：$error';
      notifyListeners();
    }
  }

  Future<void> shareFile(IpaFile file) async {
    try {
      await _platform.shareFile(file.path);
      appendLog('已打开系统分享面板：${file.name}');
    } catch (error) {
      errorMessage = '分享失败：$error';
      notifyListeners();
    }
  }

  Future<void> deleteLocalFile(IpaFile file) => deleteLocalFiles([file]);

  /// 批量删除本地 IPA 文件；静默执行，失败只写日志。
  Future<void> deleteLocalFiles(Iterable<IpaFile> files) async {
    final targets = files.toList();
    if (targets.isEmpty) return;
    for (final file in targets) {
      try {
        File(file.path).deleteSync();
        appendLog('已删除 IPA：${file.name}');
      } catch (error) {
        appendLog('删除失败：${file.name} · $error');
      }
    }
    refreshLocalFiles(notify: false);
    notifyListeners();
  }

  Future<void> setOutputDirectory(String path) async {
    settings = settings.copyWith(outputDirectory: path);
    await _saveSettings();
    refreshLocalFiles(notify: false);
    notifyListeners();
  }

  Future<void> updateSettings({
    bool? includeAppId,
    bool? includeMinIos,
    bool? includeAccount,
  }) async {
    settings = settings.copyWith(
      includeAppId: includeAppId,
      includeMinIos: includeMinIos,
      includeAccount: includeAccount,
    );
    await _saveSettings();
    notifyListeners();
  }

  Future<void> setThemeMode(AppThemeMode mode) async {
    if (settings.themeMode == mode) return;
    settings = settings.copyWith(themeMode: mode);
    await _saveSettings();
    notifyListeners();
  }

  Future<String?> currentProxy() => _systemProxy.url();
}
