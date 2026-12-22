import Foundation

extension AppState {
    // MARK: - 登录态检查

    func checkAuth() async {
        guard let client else {
            account = nil
            isCheckingAuth = false
            errorMessage = Self.missingEngineMessage
            return
        }
        isCheckingAuth = true
        defer { isCheckingAuth = false }

        let result = try? await client.authInfo(home: activeHome, passphrase: activePassphrase)
        if let info = result.flatMap({ client.decode(AccountInfo.self, from: $0) }), info.success {
            account = info
            // 用真实登录结果补全当前账号档案的邮箱/名称/区服。
            if let profile = activeProfile {
                var updated = profile
                var changed = false
                if updated.email == nil, let email = info.email { updated.email = email; changed = true }
                if updated.name == nil, let name = info.name { updated.name = name; changed = true }
                if updated.storefront != info.storefront {
                    updated.storefront = info.storefront
                    changed = true
                }
                if changed { updateProfile(updated) }
            }
        } else {
            account = nil
        }
    }

    // MARK: - 首次迁移：把真实 HOME 已有账号导入为第一个档案

    /// 兼容旧版本：若此前已在默认 HOME 登录过，启动时将其收编为第一个账号档案。
    func migrateLegacyAccountIfNeeded() async {
        guard accounts.isEmpty, let client else { return }
        let result = try? await client.authInfo(home: nil, passphrase: nil)
        guard let info = result.flatMap({ client.decode(AccountInfo.self, from: $0) }), info.success,
              let email = info.email, !email.isEmpty else { return }
        let id = email.lowercased()
        let profile = AccountProfile(
            id: id,
            email: email,
            name: info.name,
            storefront: info.storefront,
            homeFolder: AccountStore.availableHomeFolder(for: id)
        )
        // 旧账号状态在真实 HOME，复制其 .ipatool 到新档案目录，避免重新登录。
        AccountStore.copyLegacyState(to: profile)
        var list = accounts
        list.append(profile)
        saveProfiles(list)
        activeAccountID = profile.id
        appendLog("已导入此前登录的账号：\(email)")
        await checkAuth()
    }

    // MARK: - 登录两阶段流程

    /// 第一轮不传验证码；ipatool 报告需要双重认证时再单独弹窗询问。
    func login(email: String, password: String, passphrase: String, remember: Bool) async {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, !password.isEmpty else {
            errorMessage = "请填写邮箱和密码。"
            return
        }
        pendingEmail = trimmedEmail
        pendingPassword = password
        pendingPassphrase = passphrase
        pendingRemember = remember
        // 为本次登录预先分配独立 HOME 目录（2FA 两轮共用）。
        let id = trimmedEmail.lowercased()
        let folder = accounts.first { $0.id == id }?.homeFolder
            ?? AccountStore.availableHomeFolder(for: id)
        pendingHomeFolder = folder
        pendingHome = AccountStore.homeURL(forFolder: folder)
        await performLogin(code: "")
    }

    func submitTwoFactor(code: String) async {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "请输入双重认证验证码。"
            return
        }
        await performLogin(code: trimmed)
    }

    func cancelTwoFactor() {
        twoFactorRequired = false
        errorMessage = nil
        clearPendingCredentials()
    }

    private func clearPendingCredentials() {
        pendingEmail = nil
        pendingPassword = nil
        pendingPassphrase = nil
        pendingRemember = false
        pendingHome = nil
        pendingHomeFolder = nil
    }

    private func performLogin(code: String) async {
        guard let client else {
            errorMessage = Self.missingEngineMessage
            return
        }
        guard let email = pendingEmail, let password = pendingPassword else {
            errorMessage = "登录信息已失效，请重新登录。"
            twoFactorRequired = false
            return
        }

        isBusy = true
        busyTitle = code.isEmpty ? "正在登录 Apple 账号…" : "正在验证双重认证…"
        defer { isBusy = false }

        let passphrase = pendingPassphrase ?? ""
        do {
            let result = try await client.login(
                email: email,
                password: password,
                code: code,
                passphrase: passphrase,
                home: pendingHome
            )
            if result.exitCode == 0 {
                // 登录成功后读取该账号区服。
                let infoResult = try? await client.authInfo(home: pendingHome, passphrase: passphrase)
                let storefront = infoResult.flatMap { client.decode(AccountInfo.self, from: $0) }?.storefront

                let id = email.lowercased()
                let existing = accounts.first { $0.id == id }
                let profile = AccountProfile(
                    id: id,
                    email: email,
                    name: existing?.name,
                    storefront: storefront ?? existing?.storefront,
                    homeFolder: pendingHomeFolder ?? existing?.homeFolder
                        ?? AccountStore.availableHomeFolder(for: id),
                    addedAt: existing?.addedAt ?? Date()
                )
                if !passphrase.isEmpty {
                    AccountStore.savePassphrase(passphrase, for: profile.id)
                }
                upsertProfile(profile)
                activeAccountID = profile.id
                appendLog("已添加账号：\(email)（\(profile.regionLabel) 区）")
                showLogin = false
                twoFactorRequired = false
                clearPendingCredentials()
                await checkAuth()
                refreshLocalFiles()
            } else if code.isEmpty && IpatoolClient.needsTwoFactor(result) {
                twoFactorRequired = true
                showLogin = false
                errorMessage = nil
                appendLog("账号需要双重认证，请输入验证码。")
            } else {
                let detail = client.errorMessage(from: result)
                errorMessage = "登录失败：\(detail)"
                appendLog("登录失败：\(detail)")
            }
        } catch {
            errorMessage = "登录失败：\(error)"
            appendLog("登录失败：\(error)")
        }
    }

    // MARK: - 账号切换 / 删除

    func switchAccount(id: String) async {
        guard accounts.contains(where: { $0.id == id }), activeAccountID != id else { return }
        activeAccountID = id
        errorMessage = nil
        appendLog("已切换到账号：\(accounts.first { $0.id == id }?.displayName ?? id)")
        await checkAuth()
        refreshLocalFiles()
    }

    func deleteAccount(id: String) async {
        guard let profile = accounts.first(where: { $0.id == id }) else { return }
        cancelTasks(forAccountID: id)
        let list = accounts.filter { $0.id != id }
        saveProfiles(list)
        AccountStore.deletePassphrase(for: id)
        AccountStore.removeHome(for: profile)
        appendLog("已删除账号：\(profile.displayName)")
        if activeAccountID == id {
            activeAccountID = list.first?.id
            await checkAuth()
            refreshLocalFiles()
        }
    }

    func logout() async {
        guard let client else {
            errorMessage = Self.missingEngineMessage
            return
        }
        let result = try? await client.logout(home: activeHome, passphrase: activePassphrase)
        if let result, result.exitCode == 0 {
            appendLog("已退出当前账号凭据。")
            await checkAuth()
        } else {
            errorMessage = "退出失败：\(client.errorMessage(from: result))"
        }
    }

    // MARK: - 档案辅助

    /// 当前账号的可用区服列表（供搜索区服提示）。
    var availableRegions: [String] {
        Array(Set(accounts.compactMap { $0.storefront })).sorted()
    }

    private func saveProfiles(_ list: [AccountProfile]) {
        accounts = list
        AccountStore.save(list)
    }

    private func updateProfile(_ profile: AccountProfile) {
        var list = accounts
        if let idx = list.firstIndex(where: { $0.id == profile.id }) {
            list[idx] = profile
        }
        saveProfiles(list)
    }

    private func upsertProfile(_ profile: AccountProfile) {
        var list = accounts.filter { $0.id != profile.id }
        list.append(profile)
        list.sort { $0.addedAt < $1.addedAt }
        saveProfiles(list)
    }

    static let missingEngineMessage = """
    未找到下载引擎 ipatool-cpp-arm64。
    请使用 ./build_app.sh 重新构建应用，或设置环境变量 \(IpatoolLocator.environmentKey) 指向可执行文件。
    """
}
