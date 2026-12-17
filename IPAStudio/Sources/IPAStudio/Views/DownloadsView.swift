import SwiftUI

@MainActor
struct DownloadsView: View {
    @ObservedObject var state: AppState
    @State private var installURL: URL?
    @State private var installTitle = ""

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                PageHeading(
                    title: "下载管理",
                    subtitle: "同时下载多个 IPA，其余任务自动排队",
                    systemImage: "square.and.arrow.down.on.square"
                )

                HStack(spacing: 10) {
                    StatusTag(text: "下载中 \(state.runningDownloadCount)", systemImage: "arrow.down.circle", color: AppTheme.brandStart)
                    StatusTag(text: "排队 \(state.queuedDownloadCount)", systemImage: "clock", color: .orange)
                    StatusTag(text: "已完成 \(state.downloadTasks.filter { $0.status == .completed }.count)", systemImage: "checkmark.circle", color: .green)
                    StatusTag(text: "失败 \(state.downloadTasks.filter { $0.status == .failed }.count)", systemImage: "exclamationmark.circle", color: .red)
                    Spacer()
                    Picker("并发数", selection: Binding(
                        get: { state.settings.maxConcurrentDownloads },
                        set: { state.setMaxConcurrentDownloads($0) }
                    )) {
                        ForEach(1...5, id: \.self) { value in
                            Text("\(value) 个").tag(value)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 250)

                    Button {
                        state.clearFinishedDownloads()
                    } label: {
                        Label("清空记录", systemImage: "trash")
                    }
                    .controlSize(.small)
                    .disabled(state.downloadTasks.allSatisfy { !$0.isFinished })

                    Button {
                        state.openDownloadsFolder()
                    } label: {
                        Label("打开目录", systemImage: "folder")
                    }
                    .controlSize(.small)
                }
            }
            .padding(AppTheme.padLarge)

            if state.isInstalling || !state.installStatus.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "iphone")
                            .foregroundStyle(AppTheme.brandStart)
                        Text(state.installStatus.isEmpty ? "正在安装…" : state.installStatus)
                            .font(.caption)
                            .lineLimit(1)
                        if state.isInstalling {
                            Text("\(state.installPercent)%")
                                .font(.caption2)
                        }
                        Spacer()
                    }
                    if state.isInstalling {
                        ProgressView(value: Double(state.installPercent) / 100)
                            .tint(AppTheme.brandStart)
                    }
                }
                .padding(.horizontal, AppTheme.padLarge)
            }

            ScrollView {
                if state.downloadTasks.isEmpty {
                    EmptyStateView(
                        systemImage: "square.and.arrow.down",
                        title: "还没有下载任务",
                        message: "在「搜索与下载」里选择应用开始下载，任务会显示在这里。"
                    )
                    .padding(.top, 40)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(state.downloadTasks) { task in
                            DownloadTaskRow(
                                task: task,
                                state: state,
                                onInstall: { url, title in
                                    installURL = url
                                    installTitle = title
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
        .sheet(isPresented: Binding(
            get: { installURL != nil },
            set: { if !$0 { installURL = nil } }
        )) {
            if let installURL {
                InstallDeviceSheet(state: state, fileURL: installURL, title: installTitle)
            }
        }
    }
}

@MainActor
private struct DownloadTaskRow: View {
    let task: DownloadTask
    @ObservedObject var state: AppState
    let onInstall: (URL, String) -> Void

    private var statusColor: Color {
        switch task.status {
        case .downloading: return AppTheme.brandStart
        case .queued: return .orange
        case .completed: return .green
        case .failed: return .red
        case .cancelled: return .secondary
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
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
                StatusTag(text: task.statusLabel, systemImage: task.statusIcon, color: statusColor)
            }

            ProgressView(value: task.status == .completed ? 1 : task.progress)
                .tint(statusColor)

            HStack(spacing: 8) {
                Text(task.message.isEmpty ? task.progressDescription : "\(task.progressDescription) · \(task.message)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if task.status == .downloading {
                    Text(task.speedDescription)
                        .font(.caption2)
                }
                Spacer()
                if task.isActive {
                    Button("取消") { state.cancelDownload(id: task.id) }
                        .controlSize(.small)
                }
                if task.status == .completed, let url = task.outputURL {
                    Button {
                        onInstall(url, task.app.name)
                    } label: {
                        Label("安装到手机", systemImage: "iphone.and.arrow.forward")
                    }
                    .controlSize(.small)
                }
                if task.status == .failed || task.status == .cancelled {
                    Button("重试") { state.retryDownload(id: task.id) }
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
        case .completed: return "已完成"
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
