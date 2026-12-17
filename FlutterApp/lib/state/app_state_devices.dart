import '../models/device_models.dart';
import '../models/download_task.dart';
import '../models/store_app.dart';
import '../services/device_client.dart';
import 'app_state.dart';

extension AppStateDevices on AppState {
  /// 把本地 IPA 加入安装队列。
  DownloadTask enqueueInstallFile({
    required String filePath,
    required String appName,
    required ConnectedDevice device,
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
    downloadTasks.add(task);
    _prepareInstall(task, device);
    return task;
  }

  /// 把已下载任务加入安装队列。
  void enqueueInstall(DownloadTask task, ConnectedDevice device) {
    if (task.outputPath == null || task.status != DownloadStatus.completed) {
      return;
    }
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
      errorMessage = '未找到设备工具，请重新构建应用。';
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
      appendLog('安装完成：${task.app.name} · ${device.displayName}\n$output');
    } else {
      task.installStatus = InstallStatus.failed;
      task.installError = output.isEmpty ? '退出码 ${result.exitCode}' : output;
      installStatus = '安装失败 · ${device.displayName}';
      errorMessage = '安装失败：${task.installError}';
      appendLog('安装失败：${task.app.name} · ${device.displayName} · ${task.installError}');
    }
    task.installedAt ??= DateTime.now();
    isInstalling = false;
    notifyListeners();
  }

  String _short(String udid) => udid.length > 12 ? udid.substring(0, 12) : udid;

  /// 下载完成后若检测到已连接设备，自动加入安装队列（优先 USB）。
  Future<void> autoInstallAfterDownload(DownloadTask task) async {
    if (!settings.autoInstallOnComplete) return;
    if (task.status != DownloadStatus.completed || task.outputPath == null) return;
    if (!devices.toolsAvailable(enginePath)) return;
    await scanDevices();
    if (connectedDevices.isEmpty) {
      appendLog('未发现已连接设备，跳过自动安装：${task.app.name}');
      return;
    }
    final device = connectedDevices.firstWhere(
      (item) => !item.wifi,
      orElse: () => connectedDevices.first,
    );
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

  /// 读取某台设备的已安装应用并保存快照。
  Future<void> readInstalledApps(ConnectedDevice device) async {
    isReadingDevice = true;
    updateCheckProgress = '正在读取「${device.name}」的已安装应用…';
    notifyListeners();
    try {
      final apps = await devices.installedApps(enginePath, device);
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
      errorMessage = '读取已安装应用失败：$error';
      appendLog('读取已安装应用失败：$error');
    } finally {
      isReadingDevice = false;
      updateCheckProgress = '';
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
    final checkableCount = snapshot.apps.where((app) => app.canCheckUpdates).length;
    updateCheckProgress = '正在检查更新：共 $checkableCount 个应用…';
    notifyListeners();
    try {
      final candidates = await checker.check(
        apps: snapshot.apps,
        accounts: accounts,
        accountDescription: (id) => profileFor(id)?.email ?? id,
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
