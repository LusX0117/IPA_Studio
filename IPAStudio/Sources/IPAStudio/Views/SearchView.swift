import SwiftUI

@MainActor
struct SearchView: View {
    @ObservedObject var state: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeading(
                    title: "搜索与下载",
                    subtitle: "从 App Store 查找应用，选择版本后加入下载队列",
                    systemImage: "magnifyingglass"
                )

                AccountBar(state: state)

                searchCard

                if state.activeTask != nil || state.isBusy {
                    DownloadProgressBar(state: state)
                }

                resultsSection

                selectionBar
            }
            .padding(AppTheme.padLarge)
        }
        .background(AppTheme.canvas)
        .safeAreaInset(edge: .bottom) {
            LogPanel(state: state)
        }
    }

    // MARK: 搜索卡片
    private var searchCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "查找应用", systemImage: "sparkle.magnifyingglass")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    searchField
                    searchButton
                }

                VStack(alignment: .trailing, spacing: 10) {
                    searchField
                    searchButton
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(AppTheme.pad)
        .appCard()
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(AppTheme.brandStart)
            TextField("应用名称、App Store 链接或 App ID（多个用逗号分隔）", text: $state.searchText)
                .textFieldStyle(.plain)
            if !state.searchText.isEmpty {
                Button {
                    state.searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("清空")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.radiusSmall, style: .continuous)
                .fill(AppTheme.canvas)
        )
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.radiusSmall, style: .continuous)
                .stroke(AppTheme.border, lineWidth: 1)
        )
    }

    private var searchButton: some View {
        Button {
            Task { await state.search() }
        } label: {
            Text("搜索")
                .frame(minWidth: 56)
        }
        .buttonStyle(.borderedProminent)
        .tint(AppTheme.brandStart)
        .keyboardShortcut(.defaultAction)
        .disabled(state.isBusy)
    }

    // MARK: 结果区
    @ViewBuilder
    private var resultsSection: some View {
        if state.results.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "搜索结果", systemImage: "list.bullet")
                EmptyStateView(
                    systemImage: "square.stack.3d.up",
                    title: "还没有搜索结果",
                    message: "输入应用名称、App Store 链接或 App ID，开始查找你要下载的应用。"
                )
                .frame(height: 200)
            }
            .padding(AppTheme.pad)
            .frame(maxWidth: .infinity, alignment: .leading)
            .appCard()
        } else {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(
                    title: "搜索结果",
                    systemImage: "list.bullet",
                    trailing: "共 \(state.results.count) 个结果"
                )
                LazyVStack(spacing: 10) {
                    ForEach(state.results) { app in
                        SearchResultRow(app: app, state: state)
                    }
                }
            }
        }
    }

    // MARK: 底部选择栏
    private var selectionBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                selectionControls
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                selectionControls
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .appCard(radius: AppTheme.radiusSmall)
    }

    private var selectionControls: some View {
        Group {
            StatusTag(
                text: "已选 \(state.selectedIDs.count) 个",
                systemImage: "checkmark.circle",
                color: state.selectedIDs.isEmpty ? .secondary : AppTheme.brandStart
            )
            Button {
                state.startDownloadSelected()
            } label: {
                Label("下载选中最新版", systemImage: "arrow.down.to.line")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .tint(AppTheme.brandStart)
            .disabled(state.selectedIDs.isEmpty || state.account == nil || state.isBusy)

            Button("清空选择") { state.selectedIDs.removeAll() }
                .controlSize(.small)
                .disabled(state.selectedIDs.isEmpty)
        }
    }
}

// MARK: - 结果卡片
@MainActor
private struct SearchResultRow: View {
    let app: StoreApp
    @ObservedObject var state: AppState

    private var selected: Bool { state.selectedIDs.contains(app.id) }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 12) {
                resultIdentity
                Spacer(minLength: 8)
                resultActions
            }
            VStack(alignment: .leading, spacing: 10) {
                resultIdentity
                resultActions
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .appCard(radius: AppTheme.radiusSmall)
        .opacity(selected ? 1.0 : 0.96)
    }

    private var resultIdentity: some View {
        HStack(spacing: 12) {
            Toggle("", isOn: Binding(
                get: { selected },
                set: { enabled in
                    if enabled { state.selectedIDs.insert(app.id) } else { state.selectedIDs.remove(app.id) }
                }
            ))
            .labelsHidden()
            .toggleStyle(.checkbox)

            AppIconTile(name: app.name, seed: app.appID, size: 42)

            VStack(alignment: .leading, spacing: 6) {
                Text(app.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    StatusTag(text: "ID \(app.appID)", systemImage: "number", color: .secondary)
                    if !app.bundleID.isEmpty {
                        StatusTag(text: app.bundleID, systemImage: "app.badge", color: .secondary)
                    }
                }
            }
        }
    }

    private var resultActions: some View {
        HStack(spacing: 8) {
            StatusTag(
                text: app.version.isEmpty ? StoreApp.placeholderVersion : app.version,
                systemImage: "tag",
                color: AppTheme.info
            )
            VStack(spacing: 6) {
                Button("下载最新版") { state.startDownload(app: app, version: nil) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .tint(AppTheme.brandStart)
                    .disabled(state.account == nil || state.isBusy)
                Button("选版本") { Task { await state.loadVersions(for: app) } }
                    .controlSize(.small)
            }
        }
    }
}

// MARK: - 进度 / 忙碌指示
@MainActor
private struct DownloadProgressBar: View {
    @ObservedObject var state: AppState

    var body: some View {
        Group {
            if let task = state.activeTask {
                VStack(alignment: .leading, spacing: 11) {
                    HStack(spacing: 9) {
                        ZStack {
                            Circle()
                                .fill(AppTheme.brandStart.opacity(0.12))
                            Image(systemName: "arrow.down.circle.fill")
                                .foregroundStyle(AppTheme.brandStart)
                        }
                        .frame(width: 30, height: 30)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("正在下载 \(task.app.name)")
                                .font(.subheadline.weight(.semibold))
                            Text(task.versionLabel)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if !task.speedDescription.isEmpty {
                            StatusTag(text: task.speedDescription, systemImage: "bolt.fill", color: AppTheme.info)
                        }
                        Button("取消") { state.cancelDownload(id: task.id) }
                            .controlSize(.small)
                    }

                    ProgressView(value: task.progress)
                        .progressViewStyle(.linear)
                        .tint(AppTheme.brandStart)

                    HStack {
                        Text(task.progressDescription)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(task.message)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }
                .padding(AppTheme.pad)
                .appCard()
            } else if state.isBusy {
                HStack(spacing: 9) {
                    ProgressView().controlSize(.small)
                    Text(state.busyTitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .appCard(radius: AppTheme.radiusSmall)
            }
        }
    }
}
