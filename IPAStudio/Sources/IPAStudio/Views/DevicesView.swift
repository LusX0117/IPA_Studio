import SwiftUI

@MainActor
struct DevicesView: View {
    @ObservedObject var state: AppState
    @State private var showConnected = false
    @State private var showUpdateList = false

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                PageHeading(
                    title: "设备与更新",
                    subtitle: "读取手机已装应用，跨账号检查更新",
                    systemImage: "iphone"
                )

                HStack(spacing: 10) {
                    if let device = state.selectedDevice {
                        StatusTag(
                            text: "\(device.name) · iOS \(device.iosVersion.isEmpty ? "?" : device.iosVersion)",
                            systemImage: "iphone",
                            color: AppTheme.brandStart
                        )
                        StatusTag(
                            text: "\(device.apps.count) 个应用",
                            systemImage: "square.stack.3d.up",
                            color: .secondary
                        )
                    } else {
                        StatusTag(text: "尚未选择设备", systemImage: "iphone.slash", color: .secondary)
                    }
                    Spacer()
                    Button {
                        Task { await state.scanDevices() }
                        showConnected = true
                    } label: {
                        Label("扫描设备", systemImage: "wave.3.right")
                    }
                    .controlSize(.small)
                    .disabled(state.isReadingDevice)
                    if state.selectedDevice != nil {
                        Button {
                            Task { await state.refreshSelectedDevice() }
                        } label: {
                            Label("重新读取", systemImage: "arrow.clockwise")
                        }
                        .controlSize(.small)
                        .disabled(state.isReadingDevice)
                    }
                }
            }
            .padding(AppTheme.padLarge)

            if state.isReadingDevice || state.isCheckingUpdates {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(state.updateCheckProgress.isEmpty ? "处理中…" : state.updateCheckProgress)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, AppTheme.padLarge)
                .padding(.bottom, 8)
            }

            ScrollView {
                if state.deviceSnapshots.isEmpty {
                    EmptyStateView(
                        systemImage: "iphone",
                        title: "还没有设备快照",
                        message: "连接 iPhone 并信任此电脑，点击「扫描设备」后读取已安装应用。每台设备会单独保存。"
                    )
                    .padding(.top, 40)
                } else {
                    LazyVStack(spacing: 12) {
                        SectionHeader(
                            title: "已保存的设备",
                            systemImage: "devices.stack",
                            trailing: "\(state.deviceSnapshots.count) 台"
                        )
                        ForEach(state.deviceSnapshots) { snapshot in
                            DeviceRow(
                                snapshot: snapshot,
                                selected: state.selectedDevice?.udid == snapshot.udid,
                                onSelect: { state.selectDevice(udid: snapshot.udid) },
                                onDelete: { state.deleteDevice(udid: snapshot.udid) }
                            )
                        }

                        if let device = state.selectedDevice {
                            Divider().padding(.vertical, 4)
                            HStack(spacing: 10) {
                                SectionHeader(
                                    title: "已安装应用",
                                    systemImage: "square.stack.3d.up",
                                    trailing: "\(device.apps.count) 个"
                                )
                                Spacer()
                                Button {
                                    Task { await state.checkDeviceUpdates() }
                                    showUpdateList = true
                                } label: {
                                    Label("检查更新", systemImage: "arrow.triangle.2.circlepath")
                                }
                                .controlSize(.small)
                                .disabled(state.isCheckingUpdates || state.accounts.isEmpty)
                            }

                            if device.apps.isEmpty {
                                Text("没有读取到应用，请点击「重新读取」。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                                    .appCard(radius: AppTheme.radiusSmall)
                            } else {
                                ForEach(device.apps) { app in
                                    InstalledAppRow(app: app)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, AppTheme.padLarge)
                    .padding(.bottom, AppTheme.padLarge)
                }
            }
        }
        .sheet(isPresented: $showConnected) {
            ConnectedDevicesSheet(state: state)
        }
        .sheet(isPresented: $showUpdateList) {
            UpdateCandidatesSheet(state: state)
        }
    }
}

private struct DeviceRow: View {
    let snapshot: DeviceSnapshot
    let selected: Bool
    let onSelect: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(selected ? AppTheme.brandStart.opacity(0.16) : Color.secondary.opacity(0.10))
                Image(systemName: "iphone")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(selected ? AppTheme.brandStart : .secondary)
            }
            .frame(width: 40, height: 40)

            Button {
                onSelect()
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(snapshot.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text("iOS \(snapshot.iosVersion.isEmpty ? "?" : snapshot.iosVersion) · \(snapshot.connection) · \(snapshot.apps.count) 个应用")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .buttonStyle(.plain)

            if selected {
                StatusTag(text: "当前", systemImage: "checkmark", color: AppTheme.brandStart)
            }
            Button(role: .destructive) {
                onDelete()
            } label: {
                Image(systemName: "trash")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
            .help("删除此设备快照")
        }
        .padding(12)
        .appCard(radius: AppTheme.radiusSmall)
    }
}

private struct InstalledAppRow: View {
    let app: InstalledApp

    var body: some View {
        HStack(spacing: 12) {
            AppIconTile(name: app.name, seed: app.bundleID.count, size: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(app.name)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Text(app.bundleID)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            StatusTag(text: app.version.isEmpty ? "?" : app.version, systemImage: "tag", color: .secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .appCard(radius: AppTheme.radiusSmall)
    }
}

private struct ConnectedDevicesSheet: View {
    @ObservedObject var state: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            ModalHeader(
                systemImage: "wave.3.right",
                title: "连接的设备",
                subtitle: "选择设备后读取已安装应用"
            )
            if state.connectedDevices.isEmpty {
                EmptyStateView(
                    systemImage: "iphone.slash",
                    title: "没有连接设备",
                    message: "用数据线连接 iPhone，解锁并信任此电脑后重新扫描。"
                )
            } else {
                ForEach(state.connectedDevices, id: \.udid) { device in
                    Button {
                        Task {
                            await state.readInstalledApps(for: device)
                            dismiss()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "iphone")
                                .foregroundStyle(AppTheme.brandStart)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(device.name)
                                    .font(.system(size: 13, weight: .semibold))
                                Text("iOS \(device.iosVersion.isEmpty ? "?" : device.iosVersion) · \(device.connection)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                        .padding(12)
                        .appCard(radius: AppTheme.radiusSmall)
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack {
                Spacer()
                Button("关闭") { dismiss() }
            }
        }
        .padding(AppTheme.padLarge)
        .frame(minWidth: 460, minHeight: 320)
    }
}

private struct UpdateCandidatesSheet: View {
    @ObservedObject var state: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 14) {
            ModalHeader(
                systemImage: "arrow.triangle.2.circlepath",
                title: state.isCheckingUpdates ? "正在检查更新" : "发现可用更新",
                subtitle: "按设备快照与账号区服比对，勾选后加入下载队列"
            )

            if state.isCheckingUpdates {
                VStack(spacing: 12) {
                    ProgressView()
                        .frame(width: 28, height: 28)
                    Text(state.updateCheckProgress.isEmpty ? "正在检查更新…" : state.updateCheckProgress)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, minHeight: 220)
            } else if state.updateCandidates.isEmpty {
                EmptyStateView(
                    systemImage: "checkmark.circle",
                    title: "没有发现更新",
                    message: "所有应用在各账号区服下都是最新版本，或暂未找到对应区服。"
                )
            } else {
                HStack(spacing: 10) {
                    Button("全选") { state.selectAllUpdateCandidates(true) }
                        .controlSize(.small)
                    Button("取消全选") { state.selectAllUpdateCandidates(false) }
                        .controlSize(.small)
                    Spacer()
                    Text("已选 \(state.selectedUpdateIDs.count) / \(state.updateCandidates.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(state.updateCandidates) { item in
                            UpdateCandidateRow(
                                item: item,
                                selected: state.selectedUpdateIDs.contains("\(item.appID)-\(item.accountID)"),
                                onToggle: { value in
                                    state.toggleUpdateCandidate(item, selected: value)
                                }
                            )
                        }
                    }
                }
                .frame(minHeight: 220)
            }

            HStack {
                Spacer()
                Button("关闭") { dismiss() }
                if !state.isCheckingUpdates && !state.updateCandidates.isEmpty {
                    Button {
                        state.downloadSelectedUpdates()
                        dismiss()
                    } label: {
                        Label("下载选中项", systemImage: "arrow.down.to.line")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(state.selectedUpdateIDs.isEmpty)
                }
            }
        }
        .padding(AppTheme.padLarge)
        .frame(minWidth: 620, minHeight: 480)
    }
}

private struct UpdateCandidateRow: View {
    let item: UpdateCandidate
    let selected: Bool
    let onToggle: (Bool) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button {
                onToggle(!selected)
            } label: {
                Image(systemName: selected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 17))
                    .foregroundStyle(selected ? AppTheme.brandStart : .secondary)
            }
            .buttonStyle(.plain)

            AppIconTile(name: item.name, seed: item.appID.count, size: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Text(item.accountDescription)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item.installedVersion)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Image(systemName: "arrow.right")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    Text(item.latestVersion)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.brandStart)
                }
                StatusTag(text: item.storefrontLabel, systemImage: "globe", color: .secondary)
            }
        }
        .padding(11)
        .appCard(radius: AppTheme.radiusSmall)
        .contentShape(Rectangle())
        .onTapGesture { onToggle(!selected) }
    }
}
