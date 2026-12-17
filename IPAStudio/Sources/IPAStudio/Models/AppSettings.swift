import Foundation

struct AppSettings: Codable, Equatable {
    var outputDirectory: String
    var includeAppID: Bool
    var includeMinIOS: Bool
    var includeAccount: Bool
    /// 同时进行的下载任务数（1-5），其余任务排队。
    var maxConcurrentDownloads: Int
    /// 下载完成后自动安装到已连接的手机（优先 USB）。
    var autoInstallOnComplete: Bool

    static let `default` = AppSettings(
        outputDirectory: FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first?
            .appendingPathComponent("IPA Studio").path
            ?? NSHomeDirectory() + "/Downloads/IPA Studio",
        includeAppID: false,
        includeMinIOS: true,
        includeAccount: true,
        maxConcurrentDownloads: 3,
        autoInstallOnComplete: true
    )

    init(outputDirectory: String,
         includeAppID: Bool = false,
         includeMinIOS: Bool = true,
         includeAccount: Bool = true,
         maxConcurrentDownloads: Int = 3,
         autoInstallOnComplete: Bool = true) {
        self.outputDirectory = outputDirectory
        self.includeAppID = includeAppID
        self.includeMinIOS = includeMinIOS
        self.includeAccount = includeAccount
        self.maxConcurrentDownloads = min(5, max(1, maxConcurrentDownloads))
        self.autoInstallOnComplete = autoInstallOnComplete
    }

    enum CodingKeys: String, CodingKey {
        case outputDirectory, includeAppID, includeMinIOS, includeAccount, maxConcurrentDownloads, autoInstallOnComplete
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        outputDirectory = try container.decode(String.self, forKey: .outputDirectory)
        includeAppID = try container.decodeIfPresent(Bool.self, forKey: .includeAppID) ?? false
        includeMinIOS = try container.decodeIfPresent(Bool.self, forKey: .includeMinIOS) ?? true
        includeAccount = try container.decodeIfPresent(Bool.self, forKey: .includeAccount) ?? true
        maxConcurrentDownloads = try container.decodeIfPresent(Int.self, forKey: .maxConcurrentDownloads) ?? 3
        autoInstallOnComplete = try container.decodeIfPresent(Bool.self, forKey: .autoInstallOnComplete) ?? true
    }

    private static let storageKey = "ipa.settings"

    static func load() -> AppSettings {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let value = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return .default
        }
        return value
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }

    var outputDirectoryURL: URL {
        URL(fileURLWithPath: (outputDirectory as NSString).expandingTildeInPath)
    }
}
