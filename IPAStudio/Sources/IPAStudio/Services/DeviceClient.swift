import Foundation

/// 连接中的 iOS 设备。
struct ConnectedDevice: Hashable {
    let udid: String
    let name: String
    let iosVersion: String
    let model: String
    let wifi: Bool

    var connection: String { wifi ? "Wi-Fi" : "USB" }

    /// 设备名 + 型号 + UDID 尾号，避免同名设备分不清。
    var displayName: String {
        let tail = udid.count > 8 ? String(udid.suffix(8)) : udid
        return ([name, model.isEmpty ? nil : model, tail] as [String?])
            .compactMap { $0 }.joined(separator: " · ")
    }
}

/// 封装 libimobiledevice 命令行工具，读取设备与已安装应用。
///
/// 三个工具与两个 dylib 一起打包到 Contents/MacOS（与主程序同目录），
/// 因为工具二进制的 @rpath 是 @executable_path，同目录才能加载 dylib。
enum DeviceClient {
    static let idTool = "idevice_id"
    static let infoTool = "ideviceinfo"
    static let installerTool = "ideviceinstaller"

    private static var toolsDirectory: URL? {
        Bundle.main.bundleURL
            .appendingPathComponent("Contents/MacOS", isDirectory: true)
    }

    static func toolsAvailable() -> Bool {
        guard let directory = toolsDirectory else { return false }
        for name in [idTool, infoTool, installerTool] {
            let url = directory.appendingPathComponent(name)
            if !FileManager.default.isExecutableFile(atPath: url.path) { return false }
        }
        return true
    }

    private static func toolURL(_ name: String) -> URL? {
        if let override = ProcessInfo.processInfo.environment["IPATOOL_PATH"],
           !override.isEmpty,
           let external = URL(string: override)?.deletingLastPathComponent() {
            let candidate = external.appendingPathComponent(name)
            if FileManager.default.isExecutableFile(atPath: candidate.path) { return candidate }
        }
        guard let directory = toolsDirectory else { return nil }
        let url = directory.appendingPathComponent(name)
        return FileManager.default.isExecutableFile(atPath: url.path) ? url : nil
    }

    /// 枚举 USB 与 Wi-Fi 设备。
    static func listDevices() async -> [ConnectedDevice] {
        var result: [ConnectedDevice] = []
        for wifi in [false, true] {
            let flag = wifi ? "-n" : "-l"
            guard let ids = try? await run(idTool, [flag], timeout: 20) else { continue }
            for line in ids.stdout.split(whereSeparator: { $0.isNewline }) {
                let udid = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard looksLikeUDID(udid) else { continue }
                if result.contains(where: { $0.udid == udid }) { continue }
                var name = ""
                var version = ""
                var model = ""
                if let info = try? await run(infoTool, networkArgs(wifi) + ["-u", udid], timeout: 20) {
                    name = field(info.stdout, "DeviceName")
                    version = field(info.stdout, "ProductVersion")
                    model = field(info.stdout, "ProductType")
                }
                result.append(ConnectedDevice(
                    udid: udid,
                    name: name.isEmpty ? shortUDID(udid) : name,
                    iosVersion: version,
                    model: model,
                    wifi: wifi
                ))
            }
        }
        return result
    }

    /// 读取某台设备的已安装应用列表。
    static func installedApps(for device: ConnectedDevice) async -> [InstalledApp] {
        var args = networkArgs(device.wifi) + ["--udid", device.udid, "list", "--user", "--xml"]
        for attribute in [
            "CFBundleIdentifier", "CFBundleShortVersionString", "CFBundleVersion",
            "CFBundleDisplayName", "iTunesMetadata", "IsPlaceholder"
        ] {
            args += ["--attribute", attribute]
        }
        guard let result = try? await run(installerTool, args, timeout: 90),
              let data = result.stdout.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [[String: Any]] else {
            return []
        }
        return plist.compactMap { entry in
            guard let bundleID = entry["CFBundleIdentifier"] as? String, !bundleID.isEmpty else { return nil }
            var version = entry["CFBundleShortVersionString"] as? String ?? ""
            if version.isEmpty { version = entry["CFBundleVersion"] as? String ?? "" }
            var name = entry["CFBundleDisplayName"] as? String ?? ""
            if name.isEmpty { name = bundleID }
            let metadata = metadataDictionary(from: entry["iTunesMetadata"])
            return InstalledApp(
                bundleID: bundleID,
                appID: itemID(from: metadata),
                name: name,
                version: version,
                buildVersion: entry["CFBundleVersion"] as? String ?? "",
                installedAt: installTime(from: metadata),
                ownerAccount: ownerAccount(from: metadata)
            )
        }
    }

    /// 通过 USB / Wi-Fi 安装 IPA 到指定设备（AFC 暂存 + installation_proxy）。
    /// 使用 App Store 正版 IPA 时无需重签；设备需登录下载该包的 Apple ID。
    static func installIpa(
        at url: URL,
        to device: ConnectedDevice,
        onLog: (@Sendable (String) -> Void)? = nil,
        onProgress: (@Sendable (Int) -> Void)? = nil
    ) async -> CommandResult? {
        let args = networkArgs(device.wifi) + ["--udid", device.udid, "install", url.path]
        return try? await run(installerTool, args, timeout: 600, onStderrChunk: { chunk in
            for line in chunk.split(whereSeparator: { $0.isNewline }) {
                let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { continue }
                onLog?(text)
                if let match = text.range(of: #"(\d{1,3})\s*%"#, options: .regularExpression) {
                    let digits = text[match].filter { $0.isNumber }
                    if let value = Int(digits) {
                        onProgress?(min(100, max(0, value)))
                    }
                }
            }
        })
    }

    private static func metadataDictionary(from metadata: Any?) -> [String: Any] {
        if let data = metadata as? Data,
           let parsed = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            return parsed
        }
        if let direct = metadata as? [String: Any] { return direct }
        return [:]
    }

    private static func itemID(from metadata: [String: Any]) -> String {
        let raw: String
        if let number = metadata["itemId"] as? NSNumber {
            raw = number.stringValue
        } else {
            raw = metadata["itemId"] as? String ?? ""
        }
        return raw.range(of: #"^\d{6,}$"#, options: .regularExpression) != nil ? raw : ""
    }

    /// 从 iTunesMetadata 提取下载/购买账号（邮箱或数字 DSID，小写）。
    /// 常见路径：appleId、com.apple.iTunesStore.downloadInfo.accountInfo.AppleID、
    /// buyerEmail、DSPersonID / PurchaserID。
    private static func ownerAccount(from metadata: [String: Any]) -> String? {
        let emailKeys: Set<String> = ["appleid", "buyeremail"]
        let dsidKeys: Set<String> = ["dspersonid", "purchaserid"]
        var email: String?
        var dsid: String?
        func walk(_ map: [String: Any]) {
            for (key, value) in map {
                let lower = key.lowercased()
                if let nested = value as? [String: Any] {
                    walk(nested)
                    continue
                }
                let text: String?
                if let string = value as? String {
                    text = string.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                } else if let number = value as? NSNumber {
                    text = number.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                } else {
                    text = nil
                }
                guard let text, !text.isEmpty else { continue }
                let isEmail = text.contains("@")
                let isDsid = text.range(of: #"^\d{6,}$"#, options: .regularExpression) != nil
                if emailKeys.contains(lower) && (isEmail || isDsid) {
                    if email == nil { email = text }
                } else if dsidKeys.contains(lower) && isDsid {
                    if dsid == nil { dsid = text }
                }
            }
        }
        walk(metadata)
        return email ?? dsid
    }

    /// 从 storeCohort 里解析安装时间，如 `date=1797576711000`（毫秒时间戳）。
    private static func installTime(from metadata: [String: Any]) -> Date? {
        let cohort = metadata["storeCohort"] as? String ?? ""
        guard let range = cohort.range(of: #"date=(\d{10,13})"#, options: .regularExpression),
              let value = Int(cohort[range].dropFirst(5)) else { return nil }
        let seconds = value >= 100_000_000_000 ? value / 1000 : value
        return Date(timeIntervalSince1970: TimeInterval(seconds))
    }

    private static func run(
        _ tool: String,
        _ arguments: [String],
        timeout: TimeInterval,
        onStderrChunk: (@Sendable (String) -> Void)? = nil
    ) async throws -> CommandResult {
        guard let executable = toolURL(tool) else {
            throw ProcessRunnerError.missingExecutable(tool)
        }
        return try await ProcessRunner().run(
            arguments,
            executable: executable,
            timeout: timeout,
            onStderrChunk: onStderrChunk
        )
    }

    private static func networkArgs(_ wifi: Bool) -> [String] { wifi ? ["-n"] : [] }

    private static func looksLikeUDID(_ value: String) -> Bool {
        value.range(of: #"^[0-9A-Fa-f][0-9A-Fa-f-]{7,}$"#, options: .regularExpression) != nil
    }

    private static func shortUDID(_ udid: String) -> String { String(udid.prefix(12)) }

    private static func field(_ text: String, _ key: String) -> String {
        let regex = try? NSRegularExpression(
            pattern: #"^\s*\#(key):[ \t]*(.+?)[ \t]*$"#,
            options: [.anchorsMatchLines]
        )
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        // 正则里只有一个捕获组：range 0 是整个匹配，range 1 才是字段值。
        guard let match = regex?.firstMatch(in: text, range: range), match.numberOfRanges > 1 else { return "" }
        return ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
