import Foundation

struct DownloadTask: Identifiable, Equatable {
    enum Status: String {
        case queued
        case downloading
        case completed
        case failed
        case cancelled
    }

    /// 安装阶段与下载阶段分开，便于分别显示。
    enum InstallStatus: String {
        case none
        case pending
        case installing
        case completed
        case failed
    }

    let id: UUID
    let app: StoreApp
    let version: VersionOption?
    /// 入队时快照的账号 id：排队期间切换账号不影响该任务的下载账号。
    let accountID: String?
    var status: Status = .queued
    var bytesWritten: Int64 = 0
    var totalBytes: Int64?
    /// ipatool 通过 stderr 的 PROGRESS:<整数> 报告的真实下载百分比（0-100）。
    var reportedPercent: Int?
    var speed: Double = 0
    var message = ""
    var outputURL: URL?
    var createdAt = Date()
    var finishedAt: Date?

    // 安装阶段（与下载阶段独立）
    var installStatus: InstallStatus = .none
    var installDeviceName: String?
    var installDeviceUDID: String?
    var installDeviceModel: String?
    var installDeviceWifi = false
    var installError: String?
    var installedAt: Date?
    /// 静默安装任务：失败只写日志，不弹错误提示。
    var silentInstall = false

    var installStatusText: String {
        switch installStatus {
        case .none: return ""
        case .pending: return "等待安装"
        case .installing: return "正在安装"
        case .completed: return "安装完成"
        case .failed: return "安装失败"
        }
    }

    init(app: StoreApp, version: VersionOption?, accountID: String? = nil) {
        self.id = UUID()
        self.app = app
        self.version = version
        self.accountID = accountID
    }

    /// 优先使用 ipatool 报告的真实进度；无 PROGRESS 输出时回退到文件扫描估算。
    /// 参考大小来自 App Store 的当前版本，历史版本可能不准，因此非真实进度上限锁在 99%。
    var progress: Double {
        if let percent = reportedPercent {
            return Double(percent) / 100.0
        }
        guard let totalBytes, totalBytes > 0 else { return 0 }
        return min(Double(bytesWritten) / Double(totalBytes), 0.99)
    }

    var isActive: Bool {
        status == .queued || status == .downloading
    }

    var isFinished: Bool {
        status == .completed || status == .failed || status == .cancelled
    }

    var progressDescription: String {
        if reportedPercent != nil {
            if let totalBytes, totalBytes > 0 {
                let written = ByteFormat.fileSize(Int64(Double(totalBytes) * progress))
                return "\(written) / \(ByteFormat.fileSize(totalBytes)) · \(Int(progress * 100))%"
            }
            return "已下载 \(Int(progress * 100))%"
        }
        let written = ByteFormat.fileSize(bytesWritten)
        guard let totalBytes, totalBytes > 0 else { return written }
        return "\(written) / \(ByteFormat.fileSize(totalBytes)) · \(Int(progress * 100))%"
    }

    var speedDescription: String {
        ByteFormat.speed(speed)
    }

    var versionLabel: String {
        version?.displayVersion ?? app.resolvedVersionLabel
    }
}
