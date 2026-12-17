import Foundation

extension AppState {
    // MARK: - 设备快照

    /// 读取已保存的设备快照列表。
    func loadDeviceSnapshots() {
        deviceSnapshots = DeviceStore.loadAll()
        if selectedDevice == nil {
            selectedDevice = deviceSnapshots.first
        }
    }

    func selectDevice(udid: String) {
        guard let snapshot = deviceSnapshots.first(where: { $0.udid == udid }) else { return }
        selectedDevice = snapshot
        clearUpdateResults()
    }

    func clearUpdateResults() {
        updateCandidates = []
        selectedUpdateIDs = []
        updateCheckProgress = ""
    }

    /// 扫描当前连接的设备（USB 与 Wi-Fi）。
    func scanDevices() async {
        isReadingDevice = true
        updateCheckProgress = "正在扫描连接的设备…"
        defer {
            isReadingDevice = false
            updateCheckProgress = ""
        }
        guard DeviceClient.toolsAvailable() else {
            errorMessage = "未找到设备读取工具（idevice_id / ideviceinfo / ideviceinstaller）。请重新构建应用。"
            appendLog(errorMessage!)
            return
        }
        connectedDevices = await DeviceClient.listDevices()
        appendLog("扫描到 \(connectedDevices.count) 台设备。")
        if connectedDevices.isEmpty {
            errorMessage = "没有检测到已连接的 iOS 设备。请确认已解锁并信任此电脑。"
        }
    }

    /// 读取某台设备的已安装应用并保存快照。
    func readInstalledApps(for device: ConnectedDevice) async {
        isReadingDevice = true
        updateCheckProgress = "正在读取「\(device.name)」的已安装应用…"
        defer {
            isReadingDevice = false
            updateCheckProgress = ""
        }
        let apps = await DeviceClient.installedApps(for: device)
        let snapshot = DeviceSnapshot(
            udid: device.udid,
            name: device.name,
            iosVersion: device.iosVersion,
            connection: device.connection,
            capturedAt: Date(),
            apps: apps
        )
        DeviceStore.save(snapshot)
        loadDeviceSnapshots()
        selectedDevice = snapshot
        clearUpdateResults()
        appendLog("已保存「\(device.name)」的应用快照：\(apps.count) 个应用。")
    }

    /// 刷新当前设备快照（重新从手机读取）。
    func refreshSelectedDevice() async {
        guard let snapshot = selectedDevice else { return }
        let device = ConnectedDevice(
            udid: snapshot.udid,
            name: snapshot.name,
            iosVersion: snapshot.iosVersion,
            model: "",
            wifi: snapshot.connection == "Wi-Fi"
        )
        await readInstalledApps(for: device)
    }

    func deleteDevice(udid: String) {
        DeviceStore.delete(udid: udid)
        if selectedDevice?.udid == udid { selectedDevice = nil }
        clearUpdateResults()
        loadDeviceSnapshots()
        appendLog("已删除设备快照。")
    }

    // MARK: - 有线安装

    /// 把本地 IPA 加入安装队列。
    @discardableResult
    func enqueueInstallFile(filePath: URL, appName: String, device: ConnectedDevice) -> UUID {
        var task = DownloadTask(
            app: StoreApp(appID: 0, name: appName, bundleID: "", version: ""),
            version: nil
        )
        task.status = .completed
        task.outputURL = filePath
        task.message = "等待安装"
        downloadTasks.append(task)
        prepareInstall(taskID: task.id, device: device)
        return task.id
    }

    /// 把已下载任务加入安装队列。
    func enqueueInstall(taskID: UUID, device: ConnectedDevice) {
        guard let task = downloadTasks.first(where: { $0.id == taskID }),
              task.status == .completed, task.outputURL != nil else { return }
        prepareInstall(taskID: taskID, device: device)
    }

    private func prepareInstall(taskID: UUID, device: ConnectedDevice) {
        guard let index = downloadTasks.firstIndex(where: { $0.id == taskID }) else { return }
        downloadTasks[index].installStatus = .pending
        downloadTasks[index].installDeviceName = device.displayName
        downloadTasks[index].installDeviceUDID = device.udid
        downloadTasks[index].installDeviceModel = device.model
        downloadTasks[index].installDeviceWifi = device.wifi
        downloadTasks[index].installError = nil
        downloadTasks[index].installedAt = nil
        appendLog("已加入安装队列：\(downloadTasks[index].app.name) → \(device.displayName)")
        processInstallQueue()
    }

    /// 安装失败后重新入队。
    func retryInstall(taskID: UUID) {
        guard let index = downloadTasks.firstIndex(where: { $0.id == taskID }),
              downloadTasks[index].installStatus == .failed,
              downloadTasks[index].outputURL != nil else { return }
        downloadTasks[index].installStatus = .pending
        downloadTasks[index].installError = nil
        appendLog("重新排队安装：\(downloadTasks[index].app.name)")
        processInstallQueue()
    }

    /// 安装串行执行，一次只装一个。
    private func processInstallQueue() {
        guard !installQueueRunning else { return }
        installQueueRunning = true
        Task { @MainActor in
            while let next = self.downloadTasks.first(where: { $0.installStatus == .pending }) {
                await self.runInstall(taskID: next.id)
            }
            self.installQueueRunning = false
            self.isInstalling = false
            self.installStatus = ""
            self.activeInstallTaskID = nil
        }
    }

    private func runInstall(taskID: UUID) async {
        guard let index = downloadTasks.firstIndex(where: { $0.id == taskID }),
              let path = downloadTasks[index].outputURL,
              let udid = downloadTasks[index].installDeviceUDID else { return }
        let device = ConnectedDevice(
            udid: udid,
            name: downloadTasks[index].installDeviceName ?? String(udid.prefix(12)),
            iosVersion: "",
            model: downloadTasks[index].installDeviceModel ?? "",
            wifi: downloadTasks[index].installDeviceWifi
        )
        guard DeviceClient.toolsAvailable() else {
            downloadTasks[index].installStatus = .failed
            downloadTasks[index].installError = "未找到设备工具"
            errorMessage = "未找到设备工具，请重新构建应用。"
            return
        }

        activeInstallTaskID = taskID
        isInstalling = true
        downloadTasks[index].installStatus = .installing
        downloadTasks[index].installError = nil
        installDeviceName = device.displayName
        installStatus = "正在安装到 \(device.displayName)"
        appendLog("开始安装到设备：\(downloadTasks[index].app.name) → \(device.displayName)")
        let result = await DeviceClient.installIpa(
            at: path,
            to: device,
            onLog: { [weak self] text in
                Task { @MainActor in
                    self?.installStatus = "\(text) · \(device.displayName)"
                }
            }
        )
        let output = result?.stderr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            ? result?.stderr.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            : result?.stdout.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let result, result.exitCode == 0 else {
            let message = output.isEmpty ? "退出码 \(result?.exitCode ?? -1)" : output
            downloadTasks[index].installStatus = .failed
            downloadTasks[index].installError = message
            downloadTasks[index].installedAt = Date()
            installStatus = "安装失败 · \(device.displayName)"
            errorMessage = "安装失败：\(message)"
            appendLog("安装失败：\(downloadTasks[index].app.name) · \(device.displayName) · \(message)")
            isInstalling = false
            return
        }
        downloadTasks[index].installStatus = .completed
        downloadTasks[index].installedAt = Date()
        installStatus = "已安装到 \(device.displayName)"
        appendLog("安装完成：\(downloadTasks[index].app.name) · \(device.displayName)\n\(output)")
        isInstalling = false
    }

    /// 下载完成后若检测到已连接设备，自动加入安装队列（优先 USB）。
    func autoInstallAfterDownload(taskID: UUID, filePath: URL, appName: String) async {
        guard settings.autoInstallOnComplete else { return }
        guard DeviceClient.toolsAvailable() else { return }
        await scanDevices()
        guard let device = connectedDevices.first(where: { !$0.wifi }) ?? connectedDevices.first else {
            appendLog("未发现已连接设备，跳过自动安装：\(appName)")
            return
        }
        appendLog("下载完成，自动安装到 \(device.displayName)：\(appName)")
        enqueueInstall(taskID: taskID, device: device)
    }

    // MARK: - 更新检查

    /// 跨账号轮询检查更新，产出候选清单供手动确认。
    func checkDeviceUpdates() async {
        guard let snapshot = selectedDevice else {
            errorMessage = "请先选择一台设备。"
            return
        }
        guard !accounts.isEmpty else {
            errorMessage = "请先添加一个 Apple 账号。"
            return
        }

        isCheckingUpdates = true
        clearUpdateResults()
        let checkableCount = snapshot.apps.filter { $0.canCheckUpdates }.count
        updateCheckProgress = "正在检查更新：共 \(checkableCount) 个应用…"
        defer {
            isCheckingUpdates = false
            updateCheckProgress = ""
        }
        let descriptions = Dictionary(uniqueKeysWithValues: accounts.map {
            ($0.id, $0.email ?? $0.id)
        })
        let candidates = await UpdateChecker.check(
            apps: snapshot.apps,
            accounts: accounts,
            accountDescriptions: descriptions,
            onLog: { [weak self] message in
                self?.updateCheckProgress = message
                self?.appendLog(message)
            }
        )
        updateCandidates = candidates
        selectedUpdateIDs = Set(candidates.map { candidateKey($0) })
        appendLog("检查完成：发现 \(candidates.count) 个可更新应用。")
    }

    private func candidateKey(_ item: UpdateCandidate) -> String {
        "\(item.appID)-\(item.accountID)"
    }

    func toggleUpdateCandidate(_ item: UpdateCandidate, selected: Bool) {
        let key = candidateKey(item)
        if selected {
            selectedUpdateIDs.insert(key)
        } else {
            selectedUpdateIDs.remove(key)
        }
    }

    func selectAllUpdateCandidates(_ selected: Bool) {
        selectedUpdateIDs = selected
            ? Set(updateCandidates.map { candidateKey($0) })
            : []
    }

    /// 把勾选的候选项加入下载队列，每个任务绑定命中时的账号。
    func downloadSelectedUpdates() {
        let chosen = updateCandidates.filter { selectedUpdateIDs.contains(candidateKey($0)) }
        guard !chosen.isEmpty else {
            errorMessage = "没有勾选任何更新。"
            return
        }
        for item in chosen {
            let app = StoreApp(
                appID: Int(item.appID) ?? 0,
                name: item.name,
                bundleID: item.bundleID,
                version: item.latestVersion
            )
            startDownload(app: app, version: nil, accountID: item.accountID)
        }
        appendLog("已加入 \(chosen.count) 个更新下载任务。")
    }
}
