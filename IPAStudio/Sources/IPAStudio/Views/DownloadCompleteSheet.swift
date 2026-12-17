import SwiftUI

@MainActor
struct DownloadCompleteSheet: View {
    let file: IPAFile
    @ObservedObject var state: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(AppTheme.success.opacity(0.12))
                Image(systemName: "checkmark")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(AppTheme.success)
            }
            .frame(width: 64, height: 64)

            VStack(spacing: 5) {
                Text("下载完成")
                    .font(.title2.weight(.semibold))
                Text("IPA 已保存到本地目录")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 9) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(AppTheme.brandGradient)
                        Image(systemName: "doc.zipper")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 30, height: 30)
                    Text(file.name)
                        .font(.subheadline.weight(.semibold))
                        .textSelection(.enabled)
                        .lineLimit(2)
                }

                HStack(spacing: 6) {
                    StatusTag(text: "版本 \(file.versionText)", systemImage: "tag", color: .secondary)
                    StatusTag(text: "iOS \(file.minIOSText)", systemImage: "iphone", color: .secondary)
                    StatusTag(text: file.sizeText, systemImage: "internaldrive", color: .secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .appCard(radius: AppTheme.radiusSmall)

            if !state.installStatus.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "iphone.and.arrow.forward")
                            .foregroundStyle(AppTheme.brandStart)
                        Text(state.installStatus)
                            .font(.caption)
                        Spacer()
                    }
                    if state.isInstalling {
                        ProgressView(value: Double(state.installPercent) / 100)
                            .tint(AppTheme.brandStart)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .appCard(radius: AppTheme.radiusSmall)
            }

            Divider().overlay(AppTheme.hairline)

            HStack(spacing: 10) {
                Button {
                    state.shareViaAirDrop(file)
                } label: {
                    Label("AirDrop", systemImage: "airplayvideo")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(AppTheme.brandStart)

                Button {
                    state.shareViaSystemPicker(file)
                } label: {
                    Label("分享", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }

            HStack(spacing: 10) {
                Button {
                    state.revealInFinder(file)
                } label: {
                    Label("在 Finder 显示", systemImage: "folder")
                }
                .controlSize(.small)
                Spacer()
                Button("完成") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .tint(AppTheme.brandStart)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(26)
        .frame(width: 450)
    }
}
