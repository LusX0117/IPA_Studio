import Foundation

/// 记录每台设备上通过本应用安装成功的 App 对应的「商店版本」。
///
/// 用来替代设备读出的 CFBundleShortVersionString 参与更新比对，
/// 避免部分 App 的商店版本（如 1.7.361）与包内版本（如 0.4.2435）
/// 编号体系不一致，导致装了最新版仍被判为需要更新。
///
/// 存储格式：`{ "设备UDID": { "bundleId": "商店版本" } }`。
enum InstalledVersionStore {
    private static var fileURL: URL? {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent("IPA Studio", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir.appendingPathComponent("installed_versions.json")
    }

    static func load() -> [String: [String: String]] {
        guard let url = fileURL,
              let data = try? Data(contentsOf: url),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        var result: [String: [String: String]] = [:]
        for (udid, value) in raw {
            guard let versions = value as? [String: String] else { continue }
            result[udid] = result[udid, default: [:]].merging(versions) { _, new in new }
        }
        return result
    }

    static func save(_ values: [String: [String: String]]) {
        guard let url = fileURL,
              let data = try? JSONSerialization.data(withJSONObject: values, options: [.prettyPrinted]) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
