import Foundation

/// 管理下载过程中的临时文件。
///
/// ipatool 会创建 `<输出路径>.dl-<pid>-<hash>` 或 `<输出路径>.parts-<pid>-<hash>` 等临时文件，
/// 完成后才改名为目标路径，因此清理按「输出文件名」前缀匹配。
enum DownloadTempFiles {
    static func remove(in directory: URL, prefix: String) {
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        ) else { return }
        for url in contents where url.lastPathComponent.hasPrefix(prefix) {
            try? FileManager.default.removeItem(at: url)
        }
    }
}

/// 查询 App Store 上的应用大小，作为下载进度的参考总量。
/// 用 actor 持有缓存，保证并发下载时读写安全。
actor AppStoreLookup {
    private var cache: [Int: Int64] = [:]

    func expectedSize(appID: Int, storefront: String?) async -> Int64? {
        if let cached = cache[appID] { return cached }
        let country = (storefront ?? "US").lowercased()
        guard let url = URL(string: "https://itunes.apple.com/lookup?id=\(appID)&country=\(country)") else { return nil }

        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = json["results"] as? [[String: Any]],
              let first = results.first else { return nil }

        let size: Int64?
        if let number = first["fileSizeBytes"] as? NSNumber {
            size = number.int64Value
        } else if let string = first["fileSizeBytes"] as? String {
            size = Int64(string)
        } else {
            size = nil
        }
        if let size { cache[appID] = size }
        return size
    }
}
