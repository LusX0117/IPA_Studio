import Foundation

/// 记录每台设备上通过本应用安装成功的 App 对应的「下载账号」。
///
/// 检查更新时优先用同一个账号，避免换号后更新下载与购买账号不一致。
/// 存储格式：`{ "设备UDID": { "bundleId": "账号id" } }`。
enum InstalledAccountStore {
    private static var fileURL: URL? {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent("IPA Studio", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir.appendingPathComponent("installed_accounts.json")
    }

    static func load() -> [String: [String: String]] {
        guard let url = fileURL,
              let data = try? Data(contentsOf: url),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        var result: [String: [String: String]] = [:]
        for (udid, value) in raw {
            guard let accounts = value as? [String: String] else { continue }
            result[udid] = result[udid, default: [:]].merging(accounts) { _, new in new }
        }
        return result
    }

    static func save(_ values: [String: [String: String]]) {
        guard let url = fileURL,
              let data = try? JSONSerialization.data(withJSONObject: values, options: [.prettyPrinted]) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
