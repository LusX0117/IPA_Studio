import SwiftUI

@MainActor
struct FilesView: View {
    @ObservedObject var state: AppState
    @State private var selectedPaths: Set<String> = []

    private var selectedFiles: [IPAFile] {
        state.localFiles.filter { selectedPaths.contains($0.id) }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                PageHeading(
                    title: "本地 IPA",
                    subtitle: state.settings.outputDirectory.isEmpty
                        ? "管理已下载的应用安装包"
                        : state.settings.outputDirectory,
                    systemImage: "folder"
                )

                HStack(spacing: 10) {
                    StatusTag(
                        text: "\(state.localFiles.count) 个文件",
                        systemImage: "doc.zipper",
                        color: AppTheme.brandStart
                    )
                    Spacer()
                    Button {
                        state.openDownloadsFolder()
                    } label: {
                        Label("打开目录", systemImage: "folder")
                    }
                    .controlSize(.small)
                    Button {
                        state.refreshLocalFiles()
                    } label: {
                        Label("刷新", systemImage: "arrow.clockwise")
                    }
                    .controlSize(.small)
                }

                HStack(spacing: 10) {
                    Button("全选") {
                        selectedPaths.formUnion(state.localFiles.map { $0.id })
                    }
                    .controlSize(.small)
                    .disabled(state.localFiles.isEmpty)
                    Button("取消全选") { selectedPaths.removeAll() }
                        .controlSize(.small)
                    Text("已选 \(selectedFiles.count)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button {
                        let chosen = selectedFiles
                        Task { await state.installLocalFiles(chosen) }
                        selectedPaths.removeAll()
                    } label: {
                        Label("批量安装", systemImage: "iphone.and.arrow.forward")
                    }
                    .controlSize(.small)
                    .disabled(selectedFiles.isEmpty)

                    Button {
                        state.deleteLocalFiles(selectedFiles)
                        selectedPaths.removeAll()
                    } label: {
                        Label("批量删除", systemImage: "trash")
                    }
                    .controlSize(.small)
                    .disabled(selectedFiles.isEmpty)
                }
            }
            .padding(AppTheme.padLarge)

            ScrollView {
                if state.localFiles.isEmpty {
                    EmptyStateView(
                        systemImage: "folder",
                        title: "这里还没有 IPA 文件",
                        message: "到「搜索与下载」里找一个应用开始下载，完成后文件会出现在这里。"
                    )
                    .padding(.horizontal, AppTheme.padLarge)
                    .padding(.top, 40)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(state.localFiles) { file in
                            FileRow(
                                file: file,
                                selected: selectedPaths.contains(file.id),
                                onToggle: { value in
                                    if value {
                                        selectedPaths.insert(file.id)
                                    } else {
                                        selectedPaths.remove(file.id)
                                    }
                                },
                                onAirDrop: { state.shareViaAirDrop(file) },
                                onShare: { state.shareViaSystemPicker(file) },
                                onReveal: { state.revealInFinder(file) },
                                onInstall: {
                                    Task { await state.installLocalFile(file) }
                                },
                                onDelete: { state.deleteLocalFile(file) }
                            )
                        }
                    }
                    .padding(.horizontal, AppTheme.padLarge)
                }

                shareNote
                    .padding(.horizontal, AppTheme.padLarge)
                    .padding(.vertical, 16)
            }
        }
        .background(AppTheme.canvas)
    }

    private var shareNote: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "分享说明", systemImage: "info.circle")
            Text("点击 AirDrop 后选择附近的 iPhone。IPA 到达「文件」App 后能否直接安装，取决于 iOS 版本与签名方式。安装与删除均静默执行，状态可在「下载管理」查看。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .appCard(radius: AppTheme.radiusSmall)
    }
}

@MainActor
private struct FileRow: View {
    let file: IPAFile
    let selected: Bool
    let onToggle: (Bool) -> Void
    let onAirDrop: () -> Void
    let onShare: () -> Void
    let onReveal: () -> Void
    let onInstall: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button {
                onToggle(!selected)
            } label: {
                Image(systemName: selected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 17))
                    .foregroundStyle(selected ? AppTheme.brandStart : .secondary)
            }
            .buttonStyle(.plain)

            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(AppTheme.brandGradient)
                Image(systemName: "doc.zipper")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 6) {
                Text(file.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    StatusTag(text: "版本 \(file.versionText)", systemImage: "tag", color: .secondary)
                    StatusTag(text: "iOS \(file.minIOSText)", systemImage: "iphone", color: .secondary)
                    StatusTag(text: file.sizeText, systemImage: "internaldrive", color: .secondary)
                    StatusTag(text: file.dateText, systemImage: "calendar", color: .secondary)
                }
            }

            Spacer(minLength: 8)

            Button("AirDrop", action: onAirDrop)
                .controlSize(.small)
            Button("分享", action: onShare)
                .controlSize(.small)
            Button {
                onInstall()
            } label: {
                Label("安装到手机", systemImage: "iphone.and.arrow.forward")
            }
            .controlSize(.small)
            Button("Finder", action: onReveal)
                .controlSize(.small)
            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help("删除此 IPA 文件")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .appCard(radius: AppTheme.radiusSmall)
    }
}
