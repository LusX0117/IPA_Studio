import Foundation
import SwiftUI

/// 应用全局状态。按职责拆分到多个扩展文件：
/// - `AppState+Account.swift`：登录态检查、登录、登出
/// - `AppState+Search.swift`：搜索与版本列表
/// - `AppState+Download.swift`：下载队列与进度
/// - `AppState+Files.swift`：本地文件、分享、设置
/// - `AppState+Devices.swift`：设备快照、跨账号更新检查
@MainActor
final class AppState: ObservableObject {
    // 账号
    @Published var account: AccountInfo?
    /// 所有已保存的账号档案（多账号）。
    @Published var accounts: [AccountProfile] = AccountStore.load()
    /// 当前激活账号的 id（邮箱小写）。nil 表示尚未选择。
    @Published var activeAccountID: String?
    @Published var isCheckingAuth = true
    @Published var showLogin = false
    @Published var showAccountManager = false
    @Published var twoFactorRequired = false

    // 登录两阶段流程的临时凭据；供 AppState+Account.swift 访问，故不用 private。
    var pendingEmail: String?
    var pendingPassword: String?
    var pendingPassphrase: String?
    var pendingRemember = false
    /// 新增账号时使用的独立 HOME 目录（登录期间先分配好）。
    var pendingHome: URL?
    /// 登录完成后要保存为档案的 HOME 目录名。
    var pendingHomeFolder: String?

    // 搜索与版本
    @Published var searchText = ""
    @Published var results: [StoreApp] = []
    @Published var selectedIDs: Set<Int> = []
    @Published var versionApps: StoreApp?
    @Published var versions: [VersionOption] = []
    @Published var isLoadingVersions = false

    // 下载
    @Published var downloadTasks: [DownloadTask] = []
    @Published var activeTaskID: UUID?
    @Published var completedFile: IPAFile?

    // 通用
    @Published var isBusy = false
    @Published var busyTitle = ""
    @Published var logs: [String] = []
    @Published var localFiles: [IPAFile] = []

    // 设备与更新
    /// 已保存的设备快照（按 UDID 分别保存）。
    @Published var deviceSnapshots: [DeviceSnapshot] = []
    /// 当前正在查看的设备快照。
    @Published var selectedDevice: DeviceSnapshot?
    /// 当前扫描到的连接中设备。
    @Published var connectedDevices: [ConnectedDevice] = []
    @Published var isReadingDevice = false
    @Published var isCheckingUpdates = false
    @Published var updateCandidates: [UpdateCandidate] = []
    @Published var selectedUpdateIDs: Set<String> = []
    @Published var updateCheckProgress = ""
    /// 每台设备已通过本应用安装的 App 对应的商店版本：{udid: {bundleId: 商店版本}}。
    @Published var installedStoreVersions: [String: [String: String]] = [:]
    /// 每台设备已通过本应用安装的 App 对应的下载账号：{udid: {bundleId: 账号id}}。
    @Published var installedAccounts: [String: [String: String]] = [:]

    // 有线安装状态
    @Published var isInstalling = false
    @Published var installStatus = ""
    @Published var installDeviceName: String?
    @Published var installPercent = 0
    @Published var activeInstallTaskID: UUID?
    var installQueueRunning = false
    /// 下载失败后可用另一账号重试的任务。
    @Published var retryAccountTaskID: UUID?
    @Published var retryAccountReason = ""

    @Published var settings = AppSettings.load()
    @Published var errorMessage: String?

    let client: IpatoolClient?

    // 下载队列的内部调度状态。跨文件扩展需要访问，因此放在主类中。
    /// 并发下载：每个任务对应一个 work task，字典键即任务 id。
    var workTasks: [UUID: Task<Void, Never>] = [:]
    var cancelledTaskIDs: Set<UUID> = []

    static let progressPollInterval: UInt64 = 200_000_000

    var runningDownloadCount: Int {
        downloadTasks.filter { $0.status == .downloading }.count
    }

    var queuedDownloadCount: Int {
        downloadTasks.filter { $0.status == .queued }.count
    }

    var activeTask: DownloadTask? {
        guard let activeTaskID else { return nil }
        return downloadTasks.first { $0.id == activeTaskID }
    }

    // MARK: - 多账号

    /// 当前激活的账号档案。
    var activeProfile: AccountProfile? {
        guard let activeAccountID else { return nil }
        return accounts.first { $0.id == activeAccountID }
    }

    /// 当前账号的独立 HOME（ipatool 状态目录），nil 表示使用真实 HOME。
    var activeHome: URL? {
        guard let profile = activeProfile else { return nil }
        return AccountStore.homeURL(for: profile)
    }

    /// 当前账号的钥匙串口令。
    var activePassphrase: String? {
        guard let id = activeAccountID else { return nil }
        return AccountStore.loadPassphrase(for: id)
    }

    /// 按账号 id 取档案 / HOME / 口令，供排队任务在入队时快照账号。
    func profile(for id: String?) -> AccountProfile? {
        guard let id else { return nil }
        return accounts.first { $0.id == id }
    }

    func home(forAccountID id: String?) -> URL? {
        guard let profile = profile(for: id) else { return nil }
        return AccountStore.homeURL(for: profile)
    }

    func passphrase(forAccountID id: String?) -> String? {
        guard let id else { return nil }
        return AccountStore.loadPassphrase(for: id)
    }

    init() {
        self.client = IpatoolLocator.url().map { IpatoolClient(executable: $0) }
        if activeAccountID == nil {
            activeAccountID = accounts.first?.id
        }
    }

    // MARK: - 初始化

    func initialize() async {
        await migrateLegacyAccountIfNeeded()
        await checkAuth()
        refreshLocalFiles()
        loadDeviceSnapshots()
        installedStoreVersions = InstalledVersionStore.load()
        installedAccounts = InstalledAccountStore.load()
    }

    // MARK: - 日志

    func appendLog(_ message: String) {
        logs.append("[\(DateFormat.time(Date()))] \(message)")
        if logs.count > Self.maxLogLines {
            logs.removeFirst(logs.count - Self.maxLogLines)
        }
    }

    func copyLogs() {
        guard !logs.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(logs.joined(separator: "\n"), forType: .string)
    }

    private static let maxLogLines = 200
}
