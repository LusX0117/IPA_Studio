import SwiftUI
import AppKit

@MainActor
struct ContentView: View {
    @StateObject private var state = AppState()
    @State private var selection: SidebarItem? = .search

    enum SidebarItem: String, Hashable {
        case search
        case downloads
        case devices
        case files
        case settings
    }

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                brandHeader

                Divider()
                    .padding(.horizontal, 12)

                List(selection: $selection) {
                    Section {
                        navLabel("搜索与下载", systemImage: "magnifyingglass", tint: AppTheme.brandStart)
                            .tag(SidebarItem.search)
                        navLabel("下载管理", systemImage: "square.and.arrow.down.on.square", tint: .blue)
                            .tag(SidebarItem.downloads)
                        navLabel("设备与更新", systemImage: "iphone", tint: .teal)
                            .tag(SidebarItem.devices)
                        navLabel("本地 IPA", systemImage: "folder", tint: .orange)
                            .tag(SidebarItem.files)
                        navLabel("设置", systemImage: "gearshape", tint: .secondary)
                            .tag(SidebarItem.settings)
                    } header: {
                        Text("工作区")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
                .frame(minWidth: 200)

                Spacer(minLength: 0)

                sidebarFooter
            }
            .background(AppTheme.canvas)
        } detail: {
            Group {
                switch selection {
                case .downloads: DownloadsView(state: state)
                case .devices: DevicesView(state: state)
                case .files: FilesView(state: state)
                case .settings: SettingsView(state: state)
                default: SearchView(state: state)
                }
            }
            .frame(minWidth: 780, minHeight: 620)
            .background(AppTheme.canvas)
        }
        .sheet(isPresented: $state.showLogin) { LoginView(state: state) }
        .sheet(isPresented: $state.showAccountManager) { AccountManagerView(state: state) }
        .sheet(isPresented: $state.twoFactorRequired) { TwoFactorView(state: state) }
        .sheet(item: $state.versionApps) { app in VersionSheet(app: app, state: state) }
        .sheet(item: $state.completedFile) { file in DownloadCompleteSheet(file: file, state: state) }
        .sheet(isPresented: Binding(
            get: { state.retryAccountTaskID != nil },
            set: { if !$0 {
                state.retryAccountTaskID = nil
                state.retryAccountReason = ""
            } }
        )) {
            RetryAccountSheet(state: state)
        }
        .alert("提示", isPresented: Binding(
            get: { state.errorMessage != nil },
            set: { if !$0 { state.errorMessage = nil } }
        )) {
            Button("好", role: .cancel) { state.errorMessage = nil }
        } message: {
            Text(state.errorMessage ?? "")
        }
        .task { await state.initialize() }
    }

    private var brandHeader: some View {
        HStack(spacing: 11) {
            BrandMark(size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text("IPA Studio")
                    .font(.system(size: 15, weight: .bold))
                Text("App 下载管理")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 20)
        .padding(.bottom, 16)
    }

    private func navLabel(_ title: String, systemImage: String, tint: Color) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(tint)
        }
    }

    private var sidebarFooter: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "bolt.fill")
                    .font(.caption)
                    .foregroundStyle(AppTheme.brandStart)
                Text("本地工具 · 无需上传")
                    .font(.caption.weight(.semibold))
            }
            Text("仅供娱乐与学习使用")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .appCard(radius: AppTheme.radiusSmall)
        .padding(14)
    }
}
