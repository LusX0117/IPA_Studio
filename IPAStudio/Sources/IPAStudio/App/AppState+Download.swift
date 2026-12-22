import Foundation

extension AppState {
    // MARK: - 入队

    func startDownload(app: StoreApp, version: VersionOption?, accountID: String? = nil) {
        // 入队时快照账号，排队期间切换账号不影响该任务。
        let resolvedID = accountID ?? activeAccountID
        downloadTasks.append(DownloadTask(app: app, version: version, accountID: resolvedID))
        appendLog("已加入下载任务：\(app.name)")
        processQueue()
    }

    func startDownloadSelected() {
        let apps = results.filter { selectedIDs.contains($0.id) }
        guard !apps.isEmpty else { return }
        for app in apps {
            downloadTasks.append(DownloadTask(app: app, version: nil, accountID: activeAccountID))
        }
        selectedIDs.removeAll()
        appendLog("已加入 \(apps.count) 个下载任务。")
        processQueue()
    }

    func cancelDownload(id: UUID? = nil) {
        let targets: [UUID]
        if let id {
            targets = [id]
        } else {
            targets = workTasks.keys.filter { taskID in
                downloadTasks.first(where: { $0.id == taskID })?.isActive == true
            }
        }
        for target in targets {
            guard let task = downloadTasks.first(where: { $0.id == target }),
                  task.isActive else { continue }
            cancelledTaskIDs.insert(target)
            workTasks[target]?.cancel()
            updateTask(id: target) {
                $0.status = .cancelled
                $0.message = "已取消"
                $0.finishedAt = Date()
            }
            if activeTaskID == target { activeTaskID = nil }
            appendLog("已取消下载：\(task.app.name)")
        }
        processQueue()
    }

    /// 账号被删除时，终止所有绑定该账号的未完成任务。
    /// 否则任务排队到执行时 HOME 已被移除，会报出含糊的失败。
    func cancelTasks(forAccountID id: String) {
        let targets = downloadTasks.filter { $0.accountID == id && $0.isActive }
        guard !targets.isEmpty else { return }
        for task in targets {
            cancelledTaskIDs.insert(task.id)
            workTasks[task.id]?.cancel()
            workTasks.removeValue(forKey: task.id)
            updateTask(id: task.id) {
                $0.status = .failed
                $0.message = "账号已删除，任务已终止"
                $0.finishedAt = Date()
            }
            if activeTaskID == task.id { activeTaskID = nil }
            appendLog("账号已删除，终止任务：\(task.app.name)")
        }
        processQueue()
    }

    /// 重新入队失败或已取消的任务。
    func retryDownload(id: UUID) {
        guard let task = downloadTasks.first(where: { $0.id == id }), !task.isActive else { return }
        updateTask(id: id) {
            $0.status = .queued
            $0.message = "等待重试"
            $0.bytesWritten = 0
            $0.totalBytes = nil
            $0.reportedPercent = nil
            $0.speed = 0
            $0.outputURL = nil
            $0.finishedAt = nil
        }
        appendLog("重新排队：\(task.app.name)")
        processQueue()
    }

    /// 从列表移除任务；正在下载的任务会先被取消。
    func removeDownload(id: UUID) {
        removeDownloads(ids: [id])
    }

    /// 批量移除任务记录（不会删除磁盘上的 IPA 文件）。
    func removeDownloads(ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        for task in downloadTasks where ids.contains(task.id) && task.isActive {
            cancelledTaskIDs.insert(task.id)
            workTasks[task.id]?.cancel()
        }
        downloadTasks.removeAll { ids.contains($0.id) }
        if let active = activeTaskID, ids.contains(active) { activeTaskID = nil }
        processQueue()
    }

    func clearFinishedDownloads() {
        downloadTasks.removeAll { $0.isFinished && $0.installStatus == .none }
    }

    func setMaxConcurrentDownloads(_ value: Int) {
        let clamped = min(5, max(1, value))
        guard settings.maxConcurrentDownloads != clamped else { return }
        settings.maxConcurrentDownloads = clamped
        saveSettings()
        processQueue()
    }

    // MARK: - 队列调度

    /// 同时运行最多 N 个任务，其余保持排队；有空位时自动补位。
    private func processQueue() {
        while workTasks.count < settings.maxConcurrentDownloads,
              let next = downloadTasks.first(where: {
                  $0.status == .queued && workTasks[$0.id] == nil
              }) {
            let id = next.id
            workTasks[id] = Task { @MainActor in
                await self.runTask(id: id)
                self.workTasks.removeValue(forKey: id)
                if self.activeTaskID == id { self.activeTaskID = self.workTasks.keys.first }
                self.processQueue()
            }
        }
    }

    private func updateTask(id: UUID, _ mutate: (inout DownloadTask) -> Void) {
        guard let index = downloadTasks.firstIndex(where: { $0.id == id }) else { return }
        mutate(&downloadTasks[index])
    }

    private func failTask(id: UUID, message: String) {
        updateTask(id: id) {
            $0.status = .failed
            $0.message = message
            $0.finishedAt = Date()
        }
        errorMessage = "下载失败：\(message)"
        appendLog("下载失败：\(message)")
        let lower = message.lowercased()
        if lower.contains("purchas") || lower.contains("not bought") ||
           lower.contains("not available") || lower.contains("unauthor") ||
           lower.contains("forbidden") || lower.contains("403") ||
           message.contains("未购买") || message.contains("无法下载") ||
           message.contains("地区") {
            retryAccountTaskID = id
            retryAccountReason = message
        }
    }

    /// 下载失败后改用另一个账号重新入队。
    func retryDownloadWithAccount(taskID: UUID, accountID: String) {
        guard let task = downloadTasks.first(where: { $0.id == taskID }) else { return }
        let replacement = DownloadTask(app: task.app, version: task.version, accountID: accountID)
        downloadTasks.removeAll { $0.id == taskID }
        downloadTasks.append(replacement)
        appendLog("改用账号 \(accountID) 重新下载：\(task.app.name)")
        retryAccountTaskID = nil
        retryAccountReason = ""
        processQueue()
    }

    // MARK: - 单个任务执行

    private func runTask(id: UUID) async {
        guard let client else {
            failTask(id: id, message: Self.missingEngineMessage)
            return
        }
        guard let task = downloadTasks.first(where: { $0.id == id }) else { return }
        let app = task.app
        let version = task.version

        activeTaskID = id
        updateTask(id: id) { $0.status = .downloading; $0.message = "准备中…" }
        defer { if activeTaskID == id { activeTaskID = nil } }

        let taskStorefront = profile(for: task.accountID)?.storefront ?? account?.storefront
        if let size = await AppStoreLookup().expectedSize(appID: app.appID, storefront: taskStorefront) {
            updateTask(id: id) { $0.totalBytes = size }
        }

        let outputDirectory = settings.outputDirectoryURL
        do {
            try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        } catch {
            failTask(id: id, message: "无法创建下载目录：\(error.localizedDescription)")
            return
        }

        let safeName = FileNameSanitizer.sanitize(app.name)
        let versionLabel = FileNameSanitizer.sanitize(task.versionLabel)
        // 并发任务用各自 id 作为临时文件前缀，避免互相清理/覆盖。
        let temporaryName = "\(safeName)_\(versionLabel)_\(id.uuidString).download.ipa"
        let temporaryURL = outputDirectory.appendingPathComponent(temporaryName)
        DownloadTempFiles.remove(in: outputDirectory, prefix: temporaryName)

        let monitor = Task { @MainActor in
            var lastBytes: Int64 = 0
            var lastTime = Date()
            while !Task.isCancelled {
                let size = DownloadTempFiles.largestSize(in: outputDirectory, prefix: temporaryName)
                let now = Date()
                let elapsed = now.timeIntervalSince(lastTime)
                if elapsed >= Self.progressSampleInterval {
                    let delta = size - lastBytes
                    self.updateTask(id: id) {
                        $0.bytesWritten = size
                        if delta > 0 { $0.speed = Double(delta) / elapsed }
                    }
                    lastBytes = size
                    lastTime = now
                }
                try? await Task.sleep(nanoseconds: Self.progressPollInterval)
            }
        }
        defer { monitor.cancel() }

        appendLog("开始下载：\(app.name)（ID \(app.appID)）")
        updateTask(id: id) { $0.message = "正在连接 App Store…" }
        // ipatool 通过 stderr 的 PROGRESS:<整数> 报告真实进度；回调来自进程读取线程，派发回主线程更新 UI。
        let result = try? await client.download(
            appID: app.appID,
            version: version,
            output: temporaryURL,
            home: home(forAccountID: task.accountID),
            passphrase: passphrase(forAccountID: task.accountID),
            onProgress: { percent in
                Task { @MainActor in
                    self.updateTask(id: id) { $0.reportedPercent = percent }
                }
            }
        )

        if Task.isCancelled || cancelledTaskIDs.contains(id) {
            cancelledTaskIDs.remove(id)
            DownloadTempFiles.remove(in: outputDirectory, prefix: temporaryName)
            updateTask(id: id) { $0.status = .cancelled; $0.message = "已取消"; $0.finishedAt = Date() }
            appendLog("下载已取消：\(app.name)")
            return
        }

        guard let result, result.exitCode == 0,
              FileManager.default.fileExists(atPath: temporaryURL.path) else {
            DownloadTempFiles.remove(in: outputDirectory, prefix: temporaryName)
            failTask(id: id, message: client.errorMessage(from: result))
            return
        }

        guard let finalURL = finalizeDownload(temporaryURL: temporaryURL,
                                              app: app,
                                              version: version,
                                              versionLabel: versionLabel,
                                              safeName: safeName,
                                              accountID: task.accountID,
                                              in: outputDirectory) else {
            DownloadTempFiles.remove(in: outputDirectory, prefix: temporaryName)
            return
        }
        DownloadTempFiles.remove(in: outputDirectory, prefix: temporaryName)

        let file = IPAFile(url: finalURL)
        updateTask(id: id) {
            $0.status = .completed
            $0.bytesWritten = file.byteSize
            $0.message = "已完成"
            $0.outputURL = finalURL
            $0.finishedAt = Date()
        }
        appendLog("已保存：\(file.name)")
        refreshLocalFiles()
        Task { @MainActor in
            await self.autoInstallAfterDownload(taskID: id, filePath: finalURL, appName: app.name)
        }
    }

    /// 读取 IPA 元数据并按设置重命名，失败时记录错误并返回 nil。
    private func finalizeDownload(temporaryURL: URL,
                                  app: StoreApp,
                                  version: VersionOption?,
                                              versionLabel: String,
                                              safeName: String,
                                              accountID: String?,
                                              in outputDirectory: URL) -> URL? {
        let metadata = IPAReader.metadata(at: temporaryURL)
        let minOS = metadata?.minOS ?? version?.minimumOSVersion ?? "NA"
        let platform = metadata?.platform ?? "iOS"

        var parts = [safeName]
        if settings.includeAppID { parts.append("id\(app.appID)") }
        parts.append(versionLabel)
        if settings.includeMinIOS {
            parts.append(platform)
            parts.append("\(minOS)+")
        }
        if settings.includeAccount, let email = profile(for: accountID)?.email {
            parts.append(FileNameSanitizer.sanitize(email))
        }

        let finalName = parts.joined(separator: "_").replacingOccurrences(of: " ", with: "_") + ".ipa"
        let finalURL = outputDirectory.appendingPathComponent(finalName)

        if FileManager.default.fileExists(atPath: finalURL.path) {
            try? FileManager.default.removeItem(at: finalURL)
        }
        do {
            try FileManager.default.moveItem(at: temporaryURL, to: finalURL)
            return finalURL
        } catch {
            errorMessage = "保存 IPA 失败：\(error.localizedDescription)"
            appendLog("保存 IPA 失败：\(error.localizedDescription)")
            return nil
        }
    }
}
