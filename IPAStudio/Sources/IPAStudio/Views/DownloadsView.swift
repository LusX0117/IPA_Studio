import SwiftUI

@MainActor
struct DownloadsView: View {
    @ObservedObject var state: AppState
    @State private var page = 0
    @State private var selectedIDs: Set<UUID> = []

    private enum Page: Int, CaseIterable {
        case downloading = 0
        case downloaded = 1
        case installing = 2
        case installed = 3

        var title: String {
            switch self {
            case .downloading: return "下载中"
            case .downloaded: return "已下载"
            case .installing: return "安装中"
            case .installed: return "安装完成"
            }
        }
    }

    private var selectedTasks: [DownloadTask] {
        state.downloadTasks.filter { selectedIDs.contains($0.id) }
    }

    private var installableSelected: Int {
        selectedTasks.filter {
            $0.status == .completed && $0.installStatus == .none && $0.outputURL != nil
        }.count
    }

    private var tasks: [DownloadTask] {
        let all = state.downloadTasks
        switch Page(rawValue: page) ?? .downloading {
        case .downloading:
            return all.filter { $0.status != .completed }
        case .downloaded:
            return all.filter { $0.status == .completed && $0.installStatus == .none }
        case .installing:
            return all.filter { $0.installStatus == .pending || $0.installStatus == .installing }
        case .installed:
            return all.filter { $0.installStatus == .completed || $0.installStatus == .failed }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                PageHeading(
                    title: "下载管理",
                    subtitle: "下载与安装分开显示，支持多选批量处理；安装逐个排队执行",
                    systemImage: "square.and.arrow.down.on.square"
                )

                HStack(spacing: 10) {
                    Picker("阶段", selection: $page) {
                        ForEach(Page.allCases, id: \.rawValue) { item in
                            Text(item.title).tag(item.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)

                    Spacer()

                    Picker("并发数", selection: Binding(
                        get: { state.settings.maxConcurrentDownloads },
                        set: { state.setMaxConcurrentDownloads($0) }
                    )) {
                        ForEach(1...5, id: \.self) { value in
                            Text("\(value) 个").tag(value)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(width: 96)

                    Button {
                        state.clearFinishedDownloads()
                    } label: {
                        Label("清空记录", systemImage: "trash")
                    }
                    .controlSize(.small)

                    Button {
                        state.openDownloadsFolder()
                    } label: {
                        Label("打开目录", systemImage: "folder")
                    }
                    .controlSize(.small)
                }

                HStack(spacing: 10) {
                    Button("全选本页") {
                        selectedIDs.formUnion(tasks.map { $0.id })
                    }
                    .controlSize(.small)
                    Button("取消全选") { selectedIDs.removeAll() }
                        .controlSize(.small)
                    Text("已选 \(selectedTasks.count)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button {
                        let ids = Set(selectedTasks.map { $0.id })
                        Task { await state.installDownloads(ids: ids) }
                        selectedIDs.removeAll()
                    } label: {
                        Label("批量安装", systemImage: "iphone.and.arrow.forward")
                    }
                    .controlSize(.small)
                    .disabled(installableSelected == 0)

                    Button {
                        state.removeDownloads(ids: Set(selectedTasks.map { $0.id }))
                        selectedIDs.removeAll()
                    } label: {
                        Label("批量删除", systemImage: "trash")
                    }
                    .controlSize(.small)
                    .disabled(selectedTasks.isEmpty)
                }
            }
            .padding(AppTheme.padLarge)

            ScrollView {
                if tasks.isEmpty {
                    EmptyStateView(
                        systemImage: Page(rawValue: page)?.title == "下载中" ? "arrow.down.circle" : "square.and.arrow.down",
                        title: "当前分页暂无任务",
                        message: "下载完成后可在「已下载」页安装到手机；安装任务会进入「安装中」。"
                    )
                    .padding(.top, 40)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(tasks) { task in
                            DownloadTaskRow(
                                task: task,
                                state: state,
                                selected: selectedIDs.contains(task.id),
                                onToggle: { value in
                                    if value {
                                        selectedIDs.insert(task.id)
                                    } else {
                                        selectedIDs.remove(task.id)
                                    }
                                }
                            )
                        }
                    }
                    .padding(.horizontal, AppTheme.padLarge)
                    .padding(.bottom, AppTheme.padLarge)
                }
            }
        }
        .background(AppTheme.canvas)
    }
}

@MainActor
private struct DownloadTaskRow: View {
    let task: DownloadTask
    @ObservedObject var state: AppState
    let selected: Bool
    let onToggle: (Bool) -> Void

    private var statusColor: Color {
        switch task.status {
        case .downloading: return AppTheme.brandStart
        case .queued: return .orange
        case .completed: return .green
        case .failed: return .red
        case .cancelled: return .secondary
        }
    }

    private var installColor: Color {
        switch task.installStatus {
        case .pending: return .orange
        case .installing: return AppTheme.brandStart
        case .completed: return .green
        case .failed: return .red
        case .none: return .secondary
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Button {
                    onToggle(!selected)
                } label: {
                    Image(systemName: selected ? "checkmark.square.fill" : "square")
                        .font(.system(size: 16))
                        .foregroundStyle(selected ? AppTheme.brandStart : .secondary)
                }
                .buttonStyle(.plain)

                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(AppTheme.brandStart.opacity(0.12))
                    Image(systemName: "app.dashed")
                        .foregroundStyle(AppTheme.brandStart)
                }
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 2) {
                    Text(task.app.name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    Text("ID \(task.app.appID) · \(task.versionLabel)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 6)
                StatusTag(
                    text: task.status == .completed ? "下载完成" : task.statusLabel,
                    systemImage: task.statusIcon,
                    color: statusColor
                )
            }

            if task.status == .downloading {
                HStack(spacing: 10) {
                    ProgressView(value: task.progress)
                        .tint(statusColor)
                    if !task.speedDescription.isEmpty {
                        Text(task.speedDescription)
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(statusColor)
                            .frame(minWidth: 72, alignment: .trailing)
                    }
                }
            }

            HStack(spacing: 8) {
                if task.installStatus != .none {
                    if task.installStatus == .installing {
                        ProgressView()
                            .controlSize(.small)
                    }
                    StatusTag(
                        text: task.installStatusText,
                        systemImage: task.installStatus == .completed ? "checkmark.circle" : "iphone",
                        color: installColor
                    )
                    if let name = task.installDeviceName {
                        Text(name)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                if task.isActive {
                    Button("取消") { state.cancelDownload(id: task.id) }
                        .controlSize(.small)
                }
                if task.status == .failed || task.status == .cancelled {
                    Button("重试") { state.retryDownload(id: task.id) }
                        .controlSize(.small)
                }
                if task.status == .completed && task.installStatus == .none, task.outputURL != nil {
                    Button {
                        Task { await state.installDownload(id: task.id) }
                    } label: {
                        Label("安装到手机", systemImage: "iphone.and.arrow.forward")
                    }
                    .controlSize(.small)
                }
                if task.installStatus == .failed {
                    Button("重试安装") { state.retryInstall(taskID: task.id) }
                        .controlSize(.small)
                }
                Button {
                    state.removeDownload(id: task.id)
                } label: {
                    Image(systemName: "trash")
                }
                .controlSize(.small)
                .buttonStyle(.borderless)
                .help("移除记录")
            }

            if task.status == .completed {
                Text(task.installError ?? task.installStatusText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                Text(task.message.isEmpty ? task.progressDescription : "\(task.progressDescription) · \(task.message)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(AppTheme.pad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCard()
    }
}

extension DownloadTask {
    var statusLabel: String {
        switch status {
        case .queued: return "排队中"
        case .downloading: return "下载中"
        case .completed: return "下载完成"
        case .failed: return "失败"
        case .cancelled: return "已取消"
        }
    }

    var statusIcon: String {
        switch status {
        case .queued: return "clock"
        case .downloading: return "arrow.down.circle"
        case .completed: return "checkmark.circle"
        case .failed: return "exclamationmark.circle"
        case .cancelled: return "xmark.circle"
        }
    }
}
