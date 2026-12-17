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

    /// 通过 USB / Wi-Fi 安装 IPA，返回是否成功。
    func installIpa(at url: URL, to device: ConnectedDevice) async -> Bool {
        guard DeviceClient.toolsAvailable() else {
            errorMessage = "未找到设备工具，请重新构建应用。"
            return false
        }
        appendLog("开始安装到设备：\(device.name) · \(device.udid)")
        let result = await DeviceClient.installIpa(at: url, to: device)
        let output = result?.stderr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            ? result?.stderr.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            : result?.stdout.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let result, result.exitCode == 0 else {
            let message = output.isEmpty ? "安装失败" : output
            errorMessage = "安装失败：\(message)"
            appendLog("安装失败：\(device.name) · \(message)")
            return false
        }
        appendLog("安装完成：\(device.name)\n\(output)")
        return true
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
