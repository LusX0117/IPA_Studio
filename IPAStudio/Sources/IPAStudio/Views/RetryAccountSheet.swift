import SwiftUI

@MainActor
struct RetryAccountSheet: View {
    @ObservedObject var state: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ModalHeader(
                systemImage: "person.crop.circle.badge.questionmark",
                title: "切换下载账号",
                subtitle: "当前账号无法下载，可换成另一个账号重试"
            )

            Text("可能是未购买、地区不可用或授权失败。选择一个账号后会自动重新排队下载。")
                .font(.caption)
                .foregroundStyle(.secondary)

            if !state.retryAccountReason.isEmpty {
                Text(state.retryAccountReason)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(state.accounts) { account in
                        Button {
                            if let id = state.retryAccountTaskID {
                                state.retryDownloadWithAccount(taskID: id, accountID: account.id)
                            }
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "person.circle")
                                    .foregroundStyle(AppTheme.brandStart)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(account.displayName)
                                        .font(.system(size: 13, weight: .semibold))
                                    Text("区服 \(account.storefront?.uppercased() ?? "未知")")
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
            .frame(minHeight: 180)

            HStack {
                Spacer()
                Button("取消") { dismiss() }
            }
        }
        .padding(AppTheme.padLarge)
        .frame(minWidth: 460, minHeight: 380)
    }
}
