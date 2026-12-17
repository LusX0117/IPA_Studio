import Foundation

/// 版本号比较：数字段逐位比较，非数字段按字符串比较。
/// 返回 .orderedDescending 表示 a 更新。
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
    /// 查询单个 app 在指定区服的最新版本；查不到返回 nil。
    static func lookupVersion(appID: String, storefront: String) async -> String? {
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
        return version.isEmpty ? nil : version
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
                guard let latest = await lookupVersion(appID: app.appID, storefront: storefront) else { continue }
                if compareVersions(latest, app.version) == .orderedDescending {
                    candidates.append(UpdateCandidate(
                        appID: app.appID,
                        bundleID: app.bundleID,
                        name: app.name,
                        installedVersion: app.version,
                        latestVersion: latest,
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
