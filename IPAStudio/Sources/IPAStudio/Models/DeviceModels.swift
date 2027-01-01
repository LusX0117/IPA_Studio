import Foundation

/// 从手机读出的单个已安装应用。
struct InstalledApp: Codable, Identifiable, Hashable {
    let bundleID: String
    /// App Store numeric id（iTunesMetadata 的 itemId），可能为空。
    let appID: String
    let name: String
    /// CFBundleShortVersionString，缺失时回退 CFBundleVersion。
    let version: String
    /// CFBundleVersion（build 号）。部分 App 的商店版本对应的是这个字段，
    /// 如夸克网盘商店 10.23.5.1100、short 10.23.5、build 10.23.5.1100。
    let buildVersion: String
    /// 从 iTunesMetadata 的 storeCohort 解析出的安装时间，用于比对版本发布时间。
    let installedAt: Date?
    /// 从 iTunesMetadata 读出的下载/购买账号（邮箱或数字 DSID，小写）。
    let ownerAccount: String?

    var id: String { bundleID.isEmpty ? name : bundleID }
    var canCheckUpdates: Bool { !appID.isEmpty }

    func withVersion(_ version: String) -> InstalledApp {
        InstalledApp(
            bundleID: bundleID,
            appID: appID,
            name: name,
            version: version,
            buildVersion: buildVersion,
            installedAt: installedAt,
            ownerAccount: ownerAccount
        )
    }
}

/// 一台手机在某次读取时的快照，按 UDID 单独保存。
struct DeviceSnapshot: Codable, Identifiable, Hashable {
    let udid: String
    let name: String
    let iosVersion: String
    let connection: String
    let capturedAt: Date
    let apps: [InstalledApp]

    var id: String { udid }
}

/// 更新检查结果：某个已安装应用在某账号区服下找到的更新版本。
struct UpdateCandidate: Identifiable, Hashable {
    let appID: String
    let bundleID: String
    let name: String
    let installedVersion: String
    let latestVersion: String
    /// 命中该更新的账号 id（邮箱小写）。
    let accountID: String
    let accountDescription: String
    let storefront: String
    var selected: Bool = true

    var id: String { "\(appID)-\(accountID)" }
    var storefrontLabel: String { storefront.isEmpty ? "未知区服" : storefront.uppercased() }
}
