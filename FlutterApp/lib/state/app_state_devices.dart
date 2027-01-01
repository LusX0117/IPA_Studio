import '../models/device_models.dart';
import '../models/download_task.dart';
import '../models/ipa_file.dart';
import '../models/store_app.dart';
import '../services/device_client.dart';
import 'app_state.dart';

extension AppStateDevices on AppState {
  /// 把本地 IPA 加入安装队列。
  DownloadTask enqueueInstallFile({
    required String filePath,
    required String appName,
    required ConnectedDevice device,
    bool silent = true,
  }) {
    final task = DownloadTask(
      app: StoreApp(
        appId: 0,
        name: appName,
        bundleId: '',
        version: '',
      ),
    );
    task.status = DownloadStatus.completed;
    task.outputPath = filePath;
    task.message = '等待安装';
    task.installSilent = silent;
    downloadTasks.add(task);
    _prepareInstall(task, device);
    return task;
  }

  /// 把已下载任务加入安装队列。
  void enqueueInstall(
    DownloadTask task,
    ConnectedDevice device, {
    bool silent = true,
  }) {
    if (task.outputPath == null || task.status != DownloadStatus.completed) {
      return;
    }
    task.installSilent = silent;
    _prepareInstall(task, device);
  }

  /// 安装失败后重新入队。
  void retryInstall(String taskId) {
    for (final task in downloadTasks) {
      if (task.id != taskId ||
          task.installStatus != InstallStatus.failed ||
          task.outputPath == null) {
        continue;
      }
      task.installStatus = InstallStatus.pending;
      task.installError = null;
      appendLog('重新排队安装：${task.app.name}');
      notifyListeners();
      _processInstallQueue();
      return;
    }
  }

  void _prepareInstall(DownloadTask task, ConnectedDevice device) {
    task.installStatus = InstallStatus.pending;
    task.installDeviceName = device.displayName;
    task.installDeviceUdid = device.udid;
    task.installDeviceModel = device.model;
    task.installDeviceWifi = device.wifi;
    task.installError = null;
    task.installedAt = null;
    appendLog('已加入安装队列：${task.app.name} → ${device.displayName}');
    notifyListeners();
    _processInstallQueue();
  }

  /// 安装串行执行，一次只装一个。
  void _processInstallQueue() {
    if (installQueueRunning) return;
    installQueueRunning = true;
    _runInstallQueue();
  }

  Future<void> _runInstallQueue() async {
    try {
      while (true) {
        DownloadTask? next;
        for (final task in downloadTasks) {
          if (task.installStatus == InstallStatus.pending) {
            next = task;
            break;
          }
        }
        if (next == null) break;
        await _runInstall(next);
      }
    } finally {
      installQueueRunning = false;
      isInstalling = false;
      installStatus = '';
      activeInstallTaskId = null;
      notifyListeners();
    }
  }

  Future<void> _runInstall(DownloadTask task) async {
    final path = task.outputPath;
    final udid = task.installDeviceUdid;
    if (path == null || udid == null) {
      task.installStatus = InstallStatus.failed;
      task.installError = '缺少 IPA 文件或设备信息';
      notifyListeners();
      return;
    }
    final device = ConnectedDevice(
      udid: udid,
      name: task.installDeviceName ?? _short(udid),
      iosVersion: '',
      model: task.installDeviceModel ?? '',
      wifi: task.installDeviceWifi,
    );
    if (!devices.toolsAvailable(enginePath)) {
      task.installStatus = InstallStatus.failed;
      task.installError = '未找到设备工具';
      if (!task.installSilent) {
        errorMessage = '未找到设备工具，请重新构建应用。';
      }
      notifyListeners();
      return;
    }

    activeInstallTaskId = task.id;
    isInstalling = true;
    task.installStatus = InstallStatus.installing;
    task.installError = null;
    installDeviceName = device.displayName;
    installStatus = '正在安装到 ${device.displayName}';
    appendLog('开始安装到设备：${task.app.name} → ${device.displayName}');
    notifyListeners();

    final result = await devices.installIpa(
      enginePath,
      device,
      path,
      onLog: (message) {
        installStatus = '$message · ${device.displayName}';
        notifyListeners();
      },
    );
    final output = result.stderr.trim().isEmpty
        ? result.stdout.trim()
        : result.stderr.trim();

    if (result.exitCode == 0) {
      task.installStatus = InstallStatus.completed;
      task.installedAt = DateTime.now();
      installStatus = '已安装到 ${device.displayName}';
      await _recordInstalledStoreVersion(task, device.udid);
      appendLog('安装完成：${task.app.name} · ${device.displayName}\n$output');
    } else {
      task.installStatus = InstallStatus.failed;
      task.installError = _installErrorText(result.exitCode, output);
      installStatus = '安装失败 · ${device.displayName}';
      if (!task.installSilent) errorMessage = '安装失败：${task.installError}';
      appendLog('安装失败：${task.app.name} · ${device.displayName} · ${task.installError}');
    }
    task.installedAt ??= DateTime.now();
    isInstalling = false;
    notifyListeners();
  }

  String _short(String udid) => udid.length > 12 ? udid.substring(0, 12) : udid;

  /// 把安装失败的原始输出转成可操作的说明。
  String _installErrorText(int exitCode, String output) {
    final status = dependencyStatus;
    if (status != null && !status.allReady) {
      final missing = <String>[];
      if (!status.toolsReady) missing.add('内置设备工具');
      if (!status.appleServiceReady) missing.add('iTunes / Apple Mobile Device Support');
      if (missing.isNotEmpty) {
        return '缺少依赖：${missing.join('、')}。请在「设置 → 运行环境」查看并安装后重试。';
      }
    }
    if (exitCode == 124) {
      return '安装超时。请确认手机已解锁并信任此电脑、数据线连接稳定，然后重试。';
    }
    if (output == '无法启动安装工具') {
      return '无法启动安装工具。请确认已安装 iTunes，并在「设置 → 运行环境」重新检测依赖。';
    }
    return output.isEmpty ? '退出码 $exitCode' : output;
  }

  /// 安装成功后记录该 App 对应的商店版本，供更新检查比对。
  /// 只有从商店下载的任务才带有效 bundleId，本地 IPA 安装跳过。
  Future<void> _recordInstalledStoreVersion(
    DownloadTask task,
    String udid,
  ) async {
    final bundleId = task.app.bundleId.trim();
    final accountId = task.accountId?.trim() ?? '';
    if (bundleId.isNotEmpty && accountId.isNotEmpty) {
      final byAccount = Map<String, String>.from(installedAccounts[udid] ?? {});
      if (byAccount[bundleId] != accountId) {
        byAccount[bundleId] = accountId;
        installedAccounts[udid] = byAccount;
        await installedAccountStorage.save(installedAccounts);
        appendLog('已记录安装账号：$bundleId → $accountId');
      }
    }
    final version = task.version?.displayVersion.trim() ??
        task.app.version.trim();
    if (bundleId.isEmpty ||
        version.isEmpty ||
        version == StoreApp.placeholderVersion) {
      return;
    }
    final byBundle = Map<String, String>.from(installedStoreVersions[udid] ?? {});
    byBundle[bundleId] = version;
    installedStoreVersions[udid] = byBundle;
    await installedVersionStorage.save(installedStoreVersions);
    appendLog('已记录商店版本：$bundleId → $version');
  }

  /// 构造用于更新比对的应用列表。
  /// 优先用安装时记录的商店版本，其次用本地 IPA 文件名里的版本，
  /// 都没有才用设备读出的 CFBundleShortVersionString。
  List<InstalledApp> _appsForUpdateCheck(
    List<InstalledApp> apps,
    String udid,
  ) {
    final recorded = installedStoreVersions[udid] ?? const <String, String>{};

    // 本地 IPA 文件名：`应用名_版本_...`，按应用名兜底匹配。
    final localVersions = <String, String>{};
    for (final file in localFiles) {
      final version = file.versionText;
      if (version.isEmpty || version == '—') continue;
      final name = file.name.split('_').first.trim();
      if (name.isNotEmpty && !localVersions.containsKey(name)) {
        localVersions[name] = version;
      }
    }

    return apps.map((app) {
      var version = recorded[app.bundleId];
      version ??= localVersions[app.name];
      version ??= app.version;
      if (version == app.version) return app;
      return app.copyWith(version: version);
    }).toList();
  }

  /// 静默读取当前 USB 有线设备列表。不改动 UI 状态，不弹错误提示。
  Future<List<ConnectedDevice>> _wiredDevices() async {
    if (!devices.toolsAvailable(enginePath)) return const <ConnectedDevice>[];
    try {
      final found = await devices.listDevices(enginePath);
      return found.where((item) => !item.wifi).toList();
    } catch (error) {
      appendLog('扫描有线设备失败：$error');
      return const <ConnectedDevice>[];
    }
  }

  /// 批量安装已下载任务：只安装选中的、已完成且尚未入队的 IPA。
  Future<void> installDownloads(Iterable<String> ids) async {
    final targets = ids.toSet();
    final tasks = downloadTasks
        .where((task) =>
            targets.contains(task.id) &&
            task.status == DownloadStatus.completed &&
            task.installStatus == InstallStatus.none &&
            task.outputPath != null)
        .toList();
    if (tasks.isEmpty) return;
    final candidates = await _wiredDevices();
    if (candidates.isEmpty) {
      appendLog('未发现 USB 连接的设备，已保留 ${tasks.length} 个 IPA 文件。');
      return;
    }
    final device = candidates.first;
    for (final task in tasks) {
      appendLog('批量安装：${task.app.name} → ${device.displayName}');
      enqueueInstall(task, device);
    }
  }

  Future<void> installDownload(String id) => installDownloads([id]);

  /// 批量安装本地 IPA 文件：静默入队，安装状态在下载管理中查看。
  Future<void> installLocalFiles(Iterable<IpaFile> files) async {
    final targets = files.toList();
    if (targets.isEmpty) return;
    final candidates = await _wiredDevices();
    if (candidates.isEmpty) {
      appendLog('未发现 USB 连接的设备，仅保留 ${targets.length} 个 IPA 文件。');
      return;
    }
    final device = candidates.first;
    for (final file in targets) {
      enqueueInstallFile(
        filePath: file.path,
        appName: file.name,
        device: device,
      );
    }
  }

  Future<void> installLocalFile(IpaFile file) => installLocalFiles([file]);

  /// 下载完成后检测有线设备：有则静默安装，没有则仅保留下载文件。
  Future<void> autoInstallAfterDownload(DownloadTask task) async {
    if (task.status != DownloadStatus.completed || task.outputPath == null) {
      return;
    }
    final devicesFound = await _wiredDevices();
    if (devicesFound.isEmpty) {
      appendLog('未发现 USB 连接设备，仅保留下载文件：${task.app.name}');
      return;
    }
    final device = devicesFound.first;
    appendLog('下载完成，自动安装到 ${device.displayName}：${task.app.name}');
    enqueueInstall(task, device);
  }

  /// 读取已保存的设备快照列表。
  Future<void> loadDeviceSnapshots() async {
    deviceSnapshots = await deviceStorage.loadAll();
    // 优先保留当前选中的设备；否则选最近一次快照。
    if (selectedDevice == null && deviceSnapshots.isNotEmpty) {
      selectedDevice = deviceSnapshots.first;
    }
    notifyListeners();
  }

  void selectDevice(String udid) {
    for (final snapshot in deviceSnapshots) {
      if (snapshot.udid == udid) {
        selectedDevice = snapshot;
        clearUpdateResults();
        notifyListeners();
        return;
      }
    }
  }

  void clearUpdateResults() {
    updateCandidates = [];
    selectedUpdateIds = <String>{};
    updateCheckProgress = '';
  }

  /// 扫描当前连接的设备（USB 与 Wi-Fi）。
  Future<void> scanDevices() async {
    isReadingDevice = true;
    updateCheckProgress = '正在扫描连接的设备…';
    notifyListeners();
    try {
      if (!devices.toolsAvailable(enginePath)) {
        errorMessage = '未找到设备读取工具（idevice_id / ideviceinfo / ideviceinstaller）。请重新构建应用。';
        appendLog(errorMessage!);
        return;
      }
      connectedDevices = await devices.listDevices(enginePath);
      appendLog('扫描到 ${connectedDevices.length} 台设备。');
      if (connectedDevices.isEmpty) {
        errorMessage = '没有检测到已连接的 iOS 设备。请确认已解锁并信任此电脑。';
      }
    } catch (error) {
      errorMessage = '扫描设备失败：$error';
      appendLog('扫描设备失败：$error');
    } finally {
      isReadingDevice = false;
      updateCheckProgress = '';
      notifyListeners();
    }
  }

  /// 读取某台设备的已安装应用并保存快照。silent 用于检查更新前的自动重读。
  Future<void> readInstalledApps(
    ConnectedDevice device, {
    bool silent = false,
  }) async {
    if (!silent) {
      isReadingDevice = true;
      updateCheckProgress = '正在读取「${device.name}」的已安装应用…';
      notifyListeners();
    }
    try {
      final apps = await devices.installedApps(enginePath, device);
      if (silent && apps.isEmpty) {
        appendLog('自动重读未获取到应用列表，沿用已有快照：${device.name}');
        return;
      }
      final snapshot = DeviceSnapshot(
        udid: device.udid,
        name: device.name,
        iosVersion: device.iosVersion,
        connection: device.connection,
        capturedAt: DateTime.now(),
        apps: apps,
      );
      await deviceStorage.save(snapshot);
      await loadDeviceSnapshots();
      selectedDevice = snapshot;
      clearUpdateResults();
      appendLog('已保存「${device.name}」的应用快照：${apps.length} 个应用。');
    } catch (error) {
      if (!silent) errorMessage = '读取已安装应用失败：$error';
      appendLog('读取已安装应用失败：$error');
    } finally {
      if (!silent) {
        isReadingDevice = false;
        updateCheckProgress = '';
      }
      notifyListeners();
    }
  }

  /// 刷新当前设备快照（重新从手机读取）。
  Future<void> refreshSelectedDevice() async {
    final snapshot = selectedDevice;
    if (snapshot == null) return;
    final device = ConnectedDevice(
      udid: snapshot.udid,
      name: snapshot.name,
      iosVersion: snapshot.iosVersion,
      wifi: snapshot.connection == 'Wi-Fi',
    );
    await readInstalledApps(device);
  }

  Future<void> deleteDevice(String udid) async {
    await deviceStorage.delete(udid);
    if (selectedDevice?.udid == udid) selectedDevice = null;
    clearUpdateResults();
    await loadDeviceSnapshots();
    appendLog('已删除设备快照。');
  }

  /// 静默重新枚举已连接设备，刷新设备名/系统版本，并找到快照对应的设备。
  /// 不弹窗、不写错误提示；找不到时返回 null，沿用已有快照。
  Future<ConnectedDevice?> _connectedDeviceForSnapshot(
    DeviceSnapshot snapshot,
  ) async {
    if (!devices.toolsAvailable(enginePath)) return null;
    try {
      final found = await devices.listDevices(enginePath);
      connectedDevices = found;
      for (final device in found) {
        if (!device.wifi && device.udid == snapshot.udid) return device;
      }
      for (final device in found) {
        if (device.udid == snapshot.udid) return device;
      }
    } catch (error) {
      appendLog('重新读取设备信息失败：$error');
    }
    return null;
  }

  /// 跨账号轮询检查更新，产出候选清单供手动确认。
  Future<void> checkDeviceUpdates() async {
    final snapshot = selectedDevice;
    if (snapshot == null) {
      errorMessage = '请先选择一台设备。';
      notifyListeners();
      return;
    }
    if (accounts.isEmpty) {
      errorMessage = '请先添加一个 Apple 账号。';
      notifyListeners();
      return;
    }

    isCheckingUpdates = true;
    clearUpdateResults();
    notifyListeners();
    try {
      // 每次检查更新都静默重新读取设备信息与应用列表（含版本号）。
      var current = snapshot;
      final connected = await _connectedDeviceForSnapshot(snapshot);
      if (connected != null) {
        await readInstalledApps(connected, silent: true);
        current = selectedDevice ?? snapshot;
      }
      final checkApps = _appsForUpdateCheck(current.apps, current.udid);
      final checkableCount =
          checkApps.where((app) => app.canCheckUpdates).length;
      updateCheckProgress = '正在检查更新：共 $checkableCount 个应用…';
      notifyListeners();
      final candidates = await checker.check(
        apps: checkApps,
        accounts: accounts,
        accountDescription: (id) => profileFor(id)?.email ?? id,
        ownerAccountByBundle: installedAccounts[current.udid] ?? const <String, String>{},
        onLog: (message) {
          updateCheckProgress = message;
          notifyListeners();
          appendLog(message);
        },
      );
      updateCandidates = candidates;
      selectedUpdateIds = candidates.map((item) => _candidateKey(item)).toSet();
      appendLog('检查完成：发现 ${candidates.length} 个可更新应用。');
    } catch (error) {
      errorMessage = '检查更新失败：$error';
      appendLog('检查更新失败：$error');
    } finally {
      isCheckingUpdates = false;
      updateCheckProgress = '';
      notifyListeners();
    }
  }

  String _candidateKey(UpdateCandidate item) => '${item.appId}-${item.accountId}';

  void toggleUpdateCandidate(String key, bool selected) {
    if (selected) {
      selectedUpdateIds.add(key);
    } else {
      selectedUpdateIds.remove(key);
    }
    notifyListeners();
  }

  void selectAllUpdateCandidates(bool selected) {
    selectedUpdateIds = selected
        ? updateCandidates.map((item) => _candidateKey(item)).toSet()
        : <String>{};
    notifyListeners();
  }

  /// 把勾选的候选项加入下载队列，每个任务绑定命中时的账号。
  void downloadSelectedUpdates() {
    final chosen = updateCandidates
        .where((item) => selectedUpdateIds.contains(_candidateKey(item)))
        .toList();
    if (chosen.isEmpty) {
      errorMessage = '没有勾选任何更新。';
      notifyListeners();
      return;
    }
    for (final item in chosen) {
      final app = StoreApp(
        appId: int.tryParse(item.appId) ?? 0,
        name: item.name,
        bundleId: item.bundleId,
        version: item.latestVersion,
      );
      startDownload(app: app, accountId: item.accountId);
    }
    appendLog('已加入 ${chosen.length} 个更新下载任务。');
  }

  /// 按账号 id 取 HOME 路径（供下载任务入队时快照）。
  String? homeForAccount(String? accountId) {
    if (accountId == null) return null;
    final profile = profileFor(accountId);
    if (profile == null) return null;
    return homeForFolder(profile.homeFolder);
  }
}
