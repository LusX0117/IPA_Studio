import SwiftUI
import AppKit

@MainActor
struct SettingsView: View {
    @ObservedObject var state: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeading(
                    title: "设置",
                    subtitle: "下载位置、命名规则与运行环境",
                    systemImage: "gearshape"
                )

                downloadCard

                runtimeCard

                aboutCard
            }
            .padding(AppTheme.padLarge)
        }
        .background(AppTheme.canvas)
        .onChange(of: state.settings) { _ in state.saveSettings() }
    }

    // MARK: 下载设置
    private var downloadCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "下载", systemImage: "folder")

            VStack(alignment: .leading, spacing: 8) {
                Text("保存目录")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    TextField("下载目录", text: Binding(
                        get: { state.settings.outputDirectory },
                        set: { state.settings.outputDirectory = $0 }
                    ))
                    .textFieldStyle(.roundedBorder)
                    Button("选择…") { chooseDirectory() }
                }
            }

            Divider().overlay(AppTheme.hairline)

            VStack(alignment: .leading, spacing: 10) {
                Text("文件名包含")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                settingToggle("App ID", isOn: Binding(
                    get: { state.settings.includeAppID },
                    set: { state.settings.includeAppID = $0 }
                ))
                settingToggle("最低 iOS 版本", isOn: Binding(
                    get: { state.settings.includeMinIOS },
                    set: { state.settings.includeMinIOS = $0 }
                ))
                settingToggle("Apple 账号", isOn: Binding(
                    get: { state.settings.includeAccount },
                    set: { state.settings.includeAccount = $0 }
                ))
            }

            Divider().overlay(AppTheme.hairline)

            VStack(alignment: .leading, spacing: 8) {
                Text("同时下载任务数")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Picker("并发数", selection: Binding(
                    get: { state.settings.maxConcurrentDownloads },
                    set: { state.setMaxConcurrentDownloads($0) }
                )) {
                    ForEach(1...5, id: \.self) { value in
                        Text("\(value) 个").tag(value)
                    }
                }
                .pickerStyle(.segmented)
                Text("超出上限的任务会自动排队。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Toggle("下载完成后自动安装到手机", isOn: Binding(
                    get: { state.settings.autoInstallOnComplete },
                    set: { state.setAutoInstallOnComplete($0) }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                Text("检测到已连接设备时自动安装，优先使用 USB 设备。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Divider().overlay(AppTheme.hairline)

            Button {
                state.openDownloadsFolder()
            } label: {
                Label("在 Finder 中打开下载目录", systemImage: "folder")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(AppTheme.pad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCard()
    }

    private func settingToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .toggleStyle(.switch)
            .controlSize(.small)
    }

    // MARK: 运行环境
    private var runtimeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "运行环境", systemImage: "slider.horizontal.3")

            InfoRow(title: "系统代理", value: SystemProxy.url()?.absoluteString ?? "未检测到")
            InfoRow(title: "下载引擎", value: state.client == nil ? "未找到 ipatool-cpp" : "ipatool-cpp · macOS",
                    valueColor: state.client == nil ? AppTheme.danger : nil)
            InfoRow(title: "数据存储", value: "Apple 凭据由 ipatool 管理；口令存于本机钥匙串")
        }
        .padding(AppTheme.pad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCard()
    }

    // MARK: 关于
    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                BrandMark(size: 38)
                VStack(alignment: .leading, spacing: 3) {
                    Text("IPA Studio")
                        .font(.headline)
                    Text("IPA Studio 的原生 macOS 界面")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }

            Text("复用项目内置的下载引擎，支持搜索、版本选择、下载队列与本地 IPA 管理。界面与构建脚本主要由 AI 生成，仅供娱乐与学习使用。")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                StatusTag(text: "Hy4Flash", systemImage: "sparkles")
                StatusTag(text: "MiniMax M4", systemImage: "sparkles")
                StatusTag(text: "Space Bunny", systemImage: "sparkles")
            }
        }
        .padding(AppTheme.pad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCard()
    }

    private func chooseDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "选择"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                state.settings.outputDirectory = url.path
                state.saveSettings()
            }
        }
    }
}

@MainActor
private struct InfoRow: View {
    let title: String
    let value: String
    var valueColor: Color? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 72, alignment: .leading)
            Text(value)
                .font(.caption)
                .foregroundStyle(valueColor ?? Color.primary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
