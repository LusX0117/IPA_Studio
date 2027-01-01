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

    /// 读取某台设备的已安装应用并保存快照。silent 用于检查更新前的自动重读。
    func readInstalledApps(for device: ConnectedDevice, silent: Bool = false) async {
        if !silent {
            isReadingDevice = true
            updateCheckProgress = "正在读取「\(device.name)」的已安装应用…"
        }
        defer {
            if !silent {
                isReadingDevice = false
                updateCheckProgress = ""
            }
        }
        let apps = await DeviceClient.installedApps(for: device)
        if silent && apps.isEmpty {
            appendLog("自动重读未获取到应用列表，沿用已有快照：\(device.name)")
            return
        }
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
    func enqueueInstallFile(filePath: URL, appName: String, device: ConnectedDevice, silent: Bool = true) -> UUID {
        var task = DownloadTask(
            app: StoreApp(appID: 0, name: appName, bundleID: "", version: ""),
            version: nil
        )
        task.status = .completed
        task.outputURL = filePath
        task.message = "等待安装"
        task.silentInstall = silent
        downloadTasks.append(task)
        prepareInstall(taskID: task.id, device: device)
        return task.id
    }

    /// 把已下载任务加入安装队列。
    func enqueueInstall(taskID: UUID, device: ConnectedDevice, silent: Bool = true) {
        guard let index = downloadTasks.firstIndex(where: { $0.id == taskID }),
              downloadTasks[index].status == .completed,
              downloadTasks[index].outputURL != nil else { return }
        downloadTasks[index].silentInstall = silent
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
        let isSilent = downloadTasks[index].silentInstall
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
            if !isSilent { errorMessage = "未找到设备工具，请重新构建应用。" }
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
            if !isSilent { errorMessage = "安装失败：\(message)" }
            appendLog("安装失败：\(downloadTasks[index].app.name) · \(device.displayName) · \(message)")
            isInstalling = false
            return
        }
        downloadTasks[index].installStatus = .completed
        downloadTasks[index].installedAt = Date()
        installStatus = "已安装到 \(device.displayName)"
        recordInstalledStoreVersion(for: downloadTasks[index], udid: udid)
        appendLog("安装完成：\(downloadTasks[index].app.name) · \(device.displayName)\n\(output)")
        isInstalling = false
    }

    /// 安装成功后记录该 App 对应的商店版本，供更新检查比对。
    /// 只有从商店下载的任务才带有效 bundleID，本地 IPA 安装跳过。
    private func recordInstalledStoreVersion(for task: DownloadTask, udid: String) {
        let bundleID = task.app.bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        let accountID = (task.accountID ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !bundleID.isEmpty, !accountID.isEmpty,
           installedAccounts[udid, default: [:]][bundleID] != accountID {
            installedAccounts[udid, default: [:]][bundleID] = accountID
            InstalledAccountStore.save(installedAccounts)
            appendLog("已记录安装账号：\(bundleID) → \(accountID)")
        }
        let version = (task.version?.displayVersion ?? task.app.version)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !bundleID.isEmpty, !version.isEmpty else { return }
        installedStoreVersions[udid, default: [:]][bundleID] = version
        InstalledVersionStore.save(installedStoreVersions)
        appendLog("已记录商店版本：\(bundleID) → \(version)")
    }

    /// 构造用于更新比对的应用列表。
    /// 优先用安装时记录的商店版本，其次用本地 IPA 文件名里的版本，
    /// 都没有才用设备读出的 CFBundleShortVersionString。
    private func appsForUpdateCheck(_ apps: [InstalledApp], udid: String) -> [InstalledApp] {
        let recorded = installedStoreVersions[udid] ?? [:]
        var localVersions: [String: String] = [:]
        for file in localFiles {
            let version = file.versionText
            guard !version.isEmpty, version != "—" else { continue }
            let name = file.name.components(separatedBy: "_").first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !name.isEmpty, localVersions[name] == nil {
                localVersions[name] = version
            }
        }
        return apps.map { app in
            let version = recorded[app.bundleID] ?? localVersions[app.name] ?? app.version
            guard version != app.version else { return app }
            return app.withVersion(version)
        }
    }

    /// 静默枚举 USB 有线设备；不改动 UI 状态，不弹错误提示。
    private func wiredDevicesSilently() async -> [ConnectedDevice] {
        guard DeviceClient.toolsAvailable() else { return [] }
        let found = await DeviceClient.listDevices()
        return found.filter { !$0.wifi }
    }

    /// 批量安装已下载任务；只安装选中的、已完成且尚未入队的 IPA。
    func installDownloads(ids: Set<UUID>) async {
        let tasks = downloadTasks.filter {
            ids.contains($0.id) && $0.status == .completed &&
            $0.installStatus == .none && $0.outputURL != nil
        }
        guard !tasks.isEmpty else { return }
        let candidates = await wiredDevicesSilently()
        guard let device = candidates.first else {
            appendLog("未发现 USB 连接的设备，已保留 \(tasks.count) 个 IPA 文件。")
            return
        }
        for task in tasks {
            appendLog("批量安装：\(task.app.name) → \(device.displayName)")
            enqueueInstall(taskID: task.id, device: device)
        }
    }

    func installDownload(id: UUID) async {
        await installDownloads(ids: [id])
    }

    /// 批量安装本地 IPA 文件；静默入队，安装状态在下载管理中查看。
    func installLocalFiles(_ files: [IPAFile]) async {
        guard !files.isEmpty else { return }
        let candidates = await wiredDevicesSilently()
        guard let device = candidates.first else {
            appendLog("未发现 USB 连接的设备，仅保留 \(files.count) 个 IPA 文件。")
            return
        }
        for file in files {
            enqueueInstallFile(filePath: file.url, appName: file.name, device: device)
        }
    }

    func installLocalFile(_ file: IPAFile) async {
        await installLocalFiles([file])
    }

    /// 下载完成后检测有线设备：有则静默安装，没有则仅保留下载文件。
    func autoInstallAfterDownload(taskID: UUID, filePath: URL, appName: String) async {
        let candidates = await wiredDevicesSilently()
        guard let device = candidates.first else {
            appendLog("未发现 USB 连接设备，仅保留下载文件：\(appName)")
            return
        }
        appendLog("下载完成，自动安装到 \(device.displayName)：\(appName)")
        enqueueInstall(taskID: taskID, device: device)
    }

    // MARK: - 更新检查

    /// 静默重新枚举已连接设备，刷新设备名/系统版本，并找到快照对应的设备。
    /// 找不到时返回 nil，沿用已有快照。
    private func connectedDevice(for snapshot: DeviceSnapshot) async -> ConnectedDevice? {
        guard DeviceClient.toolsAvailable() else { return nil }
        let found = await DeviceClient.listDevices()
        connectedDevices = found
        if let usb = found.first(where: { !$0.wifi && $0.udid == snapshot.udid }) {
            return usb
        }
        return found.first { $0.udid == snapshot.udid }
    }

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
        defer {
            isCheckingUpdates = false
            updateCheckProgress = ""
        }
        // 每次检查更新都静默重新读取设备信息与应用列表（含版本号）。
        var current = snapshot
        if let connected = await connectedDevice(for: snapshot) {
            await readInstalledApps(for: connected, silent: true)
            current = selectedDevice ?? snapshot
        }
        let checkApps = appsForUpdateCheck(current.apps, udid: current.udid)
        let checkableCount = checkApps.filter { $0.canCheckUpdates }.count
        updateCheckProgress = "正在检查更新：共 \(checkableCount) 个应用…"
        let descriptions = Dictionary(uniqueKeysWithValues: accounts.map {
            ($0.id, $0.email ?? $0.id)
        })
        let candidates = await UpdateChecker.check(
            apps: checkApps,
            accounts: accounts,
            accountDescriptions: descriptions,
            ownerAccountByBundle: installedAccounts[current.udid] ?? [:],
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
