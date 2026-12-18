import Foundation

/// 版本号比较：数字段逐位比较，非数字段按字符串比较。
/// 返回 .orderedDescending 表示 a 更新。
/// 判断商店版本 latest 是否比设备上已装版本更新。
/// 部分 App 的商店对外版本与包内 CFBundleShortVersionString 编号体系不同
/// （如夸克网盘商店 10.23.5.1100、short 10.23.5、build 10.23.5.1100），
/// 仅比 short 会误报；因此 build 号形如语义版本（带点号分段，如 10.23.5.1100）
/// 时也参与比对，任一字段已覆盖商店版本即视为已最新。
/// 纯数字 build（如 758、202612162205）编号体系与商店版本无关，不参与比对。
func isUpdateAvailable(
    latest: String,
    installedVersion: String,
    buildVersion: String = "",
    installedAt: Date? = nil,
    releasedAt: Date? = nil
) -> Bool {
    guard !latest.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
    if compareVersions(latest, installedVersion) != .orderedDescending { return false }
    let build = buildVersion.trimmingCharacters(in: .whitespacesAndNewlines)
    if !build.isEmpty, build.contains("."),
       compareVersions(latest, build) != .orderedDescending { return false }
    // 安装时间不早于当前商店版本发布时间，说明装的就是当前版本，
    // 版本号体系不同也不应误报（如 Notion 商店 1.7.361、包内 0.4.2435）。
    if let installedAt, let releasedAt, installedAt >= releasedAt { return false }
    return true
}

/// App Store 查询到的版本信息。
struct StoreVersionInfo {
    let version: String
    let releaseDate: Date?
}

func compareVersions(_ a: String, _ b: String) -> ComparisonResult {
    let left = versionSegments(a)
    let right = versionSegments(b)
    let length = max(left.count, right.count)
    for index in 0..<length {
        let l = index < left.count ? left[index] : "0"
        let r = index < right.count ? right[index] : "0"
        let result: ComparisonResult
        if let ln = Int(l), let rn = Int(r) {
            result = ln == rn ? .orderedSame : (ln > rn ? .orderedDescending : .orderedAscending)
        } else {
            result = l.caseInsensitiveCompare(r)
        }
        if result != .orderedSame { return result }
    }
    return .orderedSame
}

private func versionSegments(_ version: String) -> [String] {
    let trimmed = version.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty { return ["0"] }
    let normalized = trimmed.replacingOccurrences(of: #"[^0-9A-Za-z.]+"#, with: ".", options: .regularExpression)
    return normalized.split(separator: ".").map(String.init).filter { !$0.isEmpty }
}

/// 通过 iTunes lookup 按区服查询版本，并跨账号轮询。
enum UpdateChecker {
    /// 查询单个 app 在指定区服的最新版本与发布日期；查不到返回 nil。
    static func lookupVersion(appID: String, storefront: String) async -> StoreVersionInfo? {
        let country = storefront.isEmpty ? "us" : storefront.lowercased()
        guard let url = URL(string: "https://itunes.apple.com/lookup?id=\(appID)&country=\(country)") else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = json["results"] as? [[String: Any]],
              let first = results.first else { return nil }
        let version = (first["version"] as? String) ?? ""
        guard !version.isEmpty else { return nil }
        let dateString = first["currentVersionReleaseDate"] as? String
        let releaseDate = dateString.flatMap { Self.parseDate($0) }
        return StoreVersionInfo(version: version, releaseDate: releaseDate)
    }

    private static let dateFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static func parseDate(_ text: String) -> Date? {
        dateFormatter.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }

    /// 跨账号轮询：每个应用依次尝试各账号区服，命中更新即停止该应用的后续检查。
    static func check(
        apps: [InstalledApp],
        accounts: [AccountProfile],
        accountDescriptions: [String: String],
        onLog: (@MainActor (String) -> Void)? = nil
    ) async -> [UpdateCandidate] {
        let available = accounts.filter { $0.storefront != nil }
        guard !available.isEmpty else { return [] }

        let checkable = apps.filter { $0.canCheckUpdates }
        var candidates: [UpdateCandidate] = []
        for (index, app) in checkable.enumerated() {
            await onLog?("检查更新 \(index + 1)/\(checkable.count)：\(app.name)")
            for account in available {
                guard let storefront = account.storefront else { continue }
                guard let info = await lookupVersion(appID: app.appID, storefront: storefront) else { continue }
                if isUpdateAvailable(
                    latest: info.version,
                    installedVersion: app.version,
                    buildVersion: app.buildVersion,
                    installedAt: app.installedAt,
                    releasedAt: info.releaseDate
                ) {
                    candidates.append(UpdateCandidate(
                        appID: app.appID,
                        bundleID: app.bundleID,
                        name: app.name,
                        installedVersion: app.version,
                        latestVersion: info.version,
                        accountID: account.id,
                        accountDescription: accountDescriptions[account.id] ?? account.id,
                        storefront: storefront
                    ))
                    break
                }
            }
        }
        return candidates
    }
}
