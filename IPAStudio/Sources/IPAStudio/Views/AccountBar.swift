import SwiftUI

@MainActor
struct AccountBar: View {
    @ObservedObject var state: AppState

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                accountContent
            }
            HStack(spacing: 10) {
                compactAccountContent
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .appCard()
    }

    @ViewBuilder
    private var accountContent: some View {
            if state.isCheckingAuth {
                ProgressView().controlSize(.small)
                Text("正在检查 Apple 账号登录状态…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else if let account = state.account {
                accountMenu(account: account)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(account.displayName)
                            .font(.subheadline.weight(.semibold))
                        StatusTag(text: "已登录", systemImage: "checkmark", color: AppTheme.success)
                    }
                    Text(account.email ?? "Apple 账号已连接")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                if let storefront = account.storefront {
                    StatusTag(text: "商店 \(storefront)", systemImage: "storefront", color: AppTheme.info)
                }
                Button {
                    state.showAccountManager = true
                } label: {
                    Label("账号", systemImage: "person.2")
                }
                .controlSize(.small)
                .help("管理 / 切换账号")
            } else {
                AccountAvatar(name: "?", inactive: true)

                VStack(alignment: .leading, spacing: 3) {
                    Text("尚未登录 Apple 账号")
                        .font(.subheadline.weight(.semibold))
                    Text("登录后即可搜索和下载应用")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                Button {
                    state.showLogin = true
                } label: {
                    Label("登录账号", systemImage: "person.crop.circle.badge.plus")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .tint(AppTheme.brandStart)

                if !state.accounts.isEmpty {
                    Button {
                        state.showAccountManager = true
                    } label: {
                        Image(systemName: "person.2")
                    }
                    .controlSize(.small)
                    .help("切换账号")
                }
            }
    }

    @ViewBuilder
    private var compactAccountContent: some View {
        if state.isCheckingAuth {
            ProgressView().controlSize(.small)
            Text("正在检查登录状态…")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else if let account = state.account {
            accountMenu(account: account)
            VStack(alignment: .leading, spacing: 2) {
                Text(account.displayName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(account.email ?? "Apple 账号已连接")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                state.showAccountManager = true
            } label: {
                Image(systemName: "person.2")
            }
            .controlSize(.small)
            .help("管理 / 切换账号")
        } else {
            AccountAvatar(name: "?", inactive: true)
            VStack(alignment: .leading, spacing: 2) {
                Text("尚未登录")
                    .font(.subheadline.weight(.semibold))
                Text("登录后即可搜索")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                state.showLogin = true
            } label: {
                Text("登录")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .tint(AppTheme.brandStart)
        }
    }

    /// 点击头像弹出账号切换菜单。
    private func accountMenu(account: AccountInfo) -> some View {
        Menu {
            ForEach(state.accounts) { profile in
                Button {
                    Task { await state.switchAccount(id: profile.id) }
                } label: {
                    if profile.id == state.activeAccountID {
                        Label("\(profile.displayName)（\(profile.regionLabel)）· 当前", systemImage: "checkmark")
                    } else {
                        Label("\(profile.displayName)（\(profile.regionLabel)）", systemImage: "person")
                    }
                }
            }
            Divider()
            Button {
                state.showLogin = true
            } label: {
                Label("添加账号…", systemImage: "plus")
            }
            Button {
                state.showAccountManager = true
            } label: {
                Label("管理账号…", systemImage: "gearshape")
            }
        } label: {
            AccountAvatar(name: account.displayName)
        }
        .buttonStyle(.plain)
        .help("切换账号")
    }
}

@MainActor
private struct AccountAvatar: View {
    let name: String
    var inactive: Bool = false

    private var initial: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "?" : String(trimmed.prefix(1)).uppercased()
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(inactive ? AnyShapeStyle(AppTheme.surface) : AnyShapeStyle(AppTheme.brandGradient))
            Text(initial)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(inactive ? Color.secondary : Color.white)
        }
        .frame(width: 40, height: 40)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(inactive ? AppTheme.border : Color.white.opacity(0.2), lineWidth: 1)
        )
    }
}
