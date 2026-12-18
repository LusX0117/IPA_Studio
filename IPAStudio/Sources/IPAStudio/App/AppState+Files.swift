import Foundation
import AppKit

extension AppState {
    func refreshLocalFiles() {
        let directory = settings.outputDirectoryURL
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        ) else {
            localFiles = []
            return
        }
        localFiles = contents
            .filter { $0.pathExtension.lowercased() == "ipa" }
            .map { IPAFile(url: $0) }
            .sorted { $0.name > $1.name }
    }

    func openDownloadsFolder() {
        let directory = settings.outputDirectoryURL
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        NSWorkspace.shared.open(directory)
    }

    func revealInFinder(_ file: IPAFile) {
        NSWorkspace.shared.activateFileViewerSelecting([file.url])
    }

    func deleteLocalFile(_ file: IPAFile) {
        deleteLocalFiles([file])
    }

    /// 批量删除本地 IPA 文件；静默执行，失败只写日志。
    func deleteLocalFiles(_ files: [IPAFile]) {
        guard !files.isEmpty else { return }
        for file in files {
            do {
                try FileManager.default.removeItem(at: file.url)
                appendLog("已删除 IPA：\(file.name)")
            } catch {
                appendLog("删除失败：\(file.name) · \(error.localizedDescription)")
            }
        }
        refreshLocalFiles()
    }

    func shareViaAirDrop(_ file: IPAFile) {
        if let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: [file.url]) {
            service.perform(withItems: [file.url])
            appendLog("已唤起 AirDrop：\(file.name)")
            return
        }
        appendLog("AirDrop 暂不可用，已切换到系统分享面板：\(file.name)")
        shareViaSystemPicker(file)
    }

    func shareViaSystemPicker(_ file: IPAFile) {
        let picker = NSSharingServicePicker(items: [file.url])
        if let anchor = NSApp.keyWindow?.contentView ?? NSApp.mainWindow?.contentView {
            picker.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
            appendLog("已打开系统分享面板：\(file.name)")
        } else {
            errorMessage = "无法打开分享面板，请到 Finder 中分享该文件。"
        }
    }

    func saveSettings() {
        settings.save()
        refreshLocalFiles()
    }
}
