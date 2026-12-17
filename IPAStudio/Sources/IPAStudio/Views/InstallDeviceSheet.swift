import SwiftUI

/// 选择已连接设备并把 IPA 通过 USB / Wi-Fi 安装到手机。
@MainActor
struct InstallDeviceSheet: View {
    @ObservedObject var state: AppState
    let fileURL: URL
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ModalHeader(
                systemImage: "iphone.and.arrow.forward",
                title: "安装到设备",
                subtitle: "通过 USB 或 Wi-Fi 有线通道安装 IPA"
            )

            Text(title)
                .font(.caption)
                .lineLimit(2)

            Text("请使用原装数据线连接 iPhone 并点「信任此电脑」。App Store 正版 IPA 无需重签；设备需登录下载该包的 Apple ID。")
                .font(.caption2)
                .foregroundStyle(.secondary)

            if !state.installStatus.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(state.installStatus)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if state.isInstalling {
                        ProgressView(value: Double(state.installPercent) / 100)
                            .tint(AppTheme.brandStart)
                    }
                }
            }

            if state.connectedDevices.isEmpty {
                EmptyStateView(
                    systemImage: "iphone.slash",
                    title: "没有发现设备",
                    message: "连接 iPhone、解锁并信任此电脑后重新扫描。"
                )
                .frame(minHeight: 220)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(state.connectedDevices, id: \.udid) { device in
                            Button {
                                Task {
                                    let ok = await state.installIpa(at: fileURL, to: device)
                                    if ok { dismiss() }
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: device.wifi ? "wifi" : "cable.connector")
                                        .foregroundStyle(AppTheme.brandStart)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(device.name)
                                            .font(.system(size: 13, weight: .semibold))
                                        Text("iOS \(device.iosVersion.isEmpty ? "?" : device.iosVersion) · \(device.connection) · \(short(device.udid))")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                                .padding(12)
                                .appCard(radius: AppTheme.radiusSmall)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(minHeight: 220)
            }

            HStack {
                Spacer()
                Button("关闭") { dismiss() }
            }
        }
        .padding(AppTheme.padLarge)
        .frame(minWidth: 460, minHeight: 360)
        .task { await state.scanDevices() }
    }

    private func short(_ udid: String) -> String {
        udid.count > 12 ? String(udid.prefix(12)) + "…" : udid
    }
}
