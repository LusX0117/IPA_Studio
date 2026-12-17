import Foundation

/// 按 UDID 保存每台手机的已安装应用快照，互不覆盖。
enum DeviceStore {
    private static var directory: URL? {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent("IPA Studio/Devices", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private static func fileName(for udid: String) -> String {
        let safe = udid.map { char in
            (char.isLetter || char.isNumber || char == "-" || char == "_") ? char : "_"
        }
        return "\(String(safe)).json"
    }

    static func save(_ snapshot: DeviceSnapshot) {
        guard let directory else { return }
        let url = directory.appendingPathComponent(fileName(for: snapshot.udid))
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: url, options: .atomic)
    }

    static func load(udid: String) -> DeviceSnapshot? {
        guard let directory else { return nil }
        let url = directory.appendingPathComponent(fileName(for: udid))
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(DeviceSnapshot.self, from: data)
    }

    static func loadAll() -> [DeviceSnapshot] {
        guard let directory,
              let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else {
            return []
        }
        let snapshots = files.compactMap { url -> DeviceSnapshot? in
            guard url.pathExtension.lowercased() == "json",
                  let data = try? Data(contentsOf: url),
                  let snapshot = try? JSONDecoder().decode(DeviceSnapshot.self, from: data) else { return nil }
            return snapshot
        }
        return snapshots.sorted { $0.capturedAt > $1.capturedAt }
    }

    static func delete(udid: String) {
        guard let directory else { return }
        let url = directory.appendingPathComponent(fileName(for: udid))
        try? FileManager.default.removeItem(at: url)
    }
}
