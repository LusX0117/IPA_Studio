import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/ipa_file.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'install_dialog.dart';
import 'ui_kit.dart';

class FilesPage extends StatelessWidget {
  const FilesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: PageHeading(
            title: '本地 IPA',
            subtitle: state.settings.outputDirectory.isEmpty
                ? '管理已下载的应用安装包'
                : state.settings.outputDirectory,
            icon: Icons.folder_open_rounded,
            actions: [
              OutlinedButton.icon(
                onPressed: state.openDownloadsFolder,
                icon: const Icon(Icons.folder_open_rounded, size: 16),
                label: const Text('打开目录'),
              ),
              OutlinedButton.icon(
                onPressed: () => state.refreshLocalFiles(),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('刷新'),
              ),
            ],
          ),
        ),
        Expanded(
          child: state.localFiles.isEmpty
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Card(
                    child: EmptyState(
                      icon: Icons.folder_off_outlined,
                      title: '这里还没有 IPA 文件',
                      message: '到「搜索与下载」里找一个应用开始下载，完成后文件会出现在这里。',
                    ),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 2, 24, 8),
                      child: SectionLabel(
                        icon: Icons.folder_open_rounded,
                        text: '文件列表',
                        trailing: '${state.localFiles.length} 个文件',
                      ),
                    ),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                        itemCount: state.localFiles.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final file = state.localFiles[index];
                          return _FileCard(
                            file: file,
                            supportsShare: state.supportsShareSheet,
                            onShare: () => state.shareFile(file),
                            onOpen: () => state.openFile(file),
                            onCopyPath: () => state.copyPath(file),
                            onReveal: () => state.revealInFileManager(file),
                            onInstall: () => showInstallDialog(
                              context,
                              filePath: file.path,
                              title: file.name,
                            ),
                            onDelete: () => _confirmDelete(context, state, file),
                          );
                        },
                      ),
                    ),
                  ],
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(AppRadii.md),
              border: Border.all(
                color: scheme.outlineVariant.withOpacity(0.5),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outlined,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    state.supportsShareSheet
                        ? '在系统分享面板中选择分享目标，可通过 AirDrop 发送到其他设备。IPA 能否直接安装，取决于 iOS 版本与签名方式。'
                        : '可以打开文件、在文件管理器中定位，或复制路径发送到其他设备。IPA 能否直接安装，取决于 iOS 版本与签名方式。',
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _confirmDelete(BuildContext context, AppState state, IpaFile file) {
    final scheme = Theme.of(context).colorScheme;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        icon: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppPalette.danger.withOpacity(0.1),
            borderRadius: BorderRadius.circular(AppRadii.md),
          ),
          child: Icon(
            Icons.delete_outline_rounded,
            color: AppPalette.danger,
            size: 20,
          ),
        ),
        title: const Text('删除 IPA 文件'),
        content: Text(
          '确定删除「${file.name}」吗？文件会从磁盘移除，此操作不可恢复。',
          style: TextStyle(color: scheme.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppPalette.danger),
            onPressed: () {
              state.deleteLocalFile(file);
              Navigator.of(context).pop();
            },
            child: const Text('删除'),
          ),
        ],
      ),
    );
  }
}

class _FileCard extends StatelessWidget {
  final IpaFile file;
  final bool supportsShare;
  final VoidCallback onShare;
  final VoidCallback onOpen;
  final VoidCallback onCopyPath;
  final VoidCallback onReveal;
  final VoidCallback onInstall;
  final VoidCallback onDelete;

  const _FileCard({
    required this.file,
    required this.supportsShare,
    required this.onShare,
    required this.onOpen,
    required this.onCopyPath,
    required this.onReveal,
    required this.onInstall,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                gradient: AppPalette.brandGradient,
                borderRadius: BorderRadius.circular(AppRadii.md),
                boxShadow: [
                  BoxShadow(
                    color: AppPalette.brandStart.withOpacity(0.22),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Icon(
                Icons.inventory_2_outlined,
                color: Colors.white,
                size: 21,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    file.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      InfoTag(
                        icon: Icons.label_outlined,
                        text: '版本 ${file.versionText}',
                        color: scheme.onSurfaceVariant,
                      ),
                      InfoTag(
                        icon: Icons.ios_share,
                        text: 'iOS ${file.minIosText}',
                        color: scheme.onSurfaceVariant,
                      ),
                      InfoTag(
                        icon: Icons.storage_outlined,
                        text: file.sizeText,
                        color: scheme.onSurfaceVariant,
                      ),
                      InfoTag(
                        icon: Icons.schedule_outlined,
                        text: file.dateText,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (supportsShare)
              IconButton(
                tooltip: '分享',
                icon: const Icon(Icons.ios_share, size: 18),
                onPressed: onShare,
              )
            else ...[
              IconButton(
                tooltip: '打开文件',
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                onPressed: onOpen,
              ),
              IconButton(
                tooltip: '复制路径',
                icon: const Icon(Icons.copy_outlined, size: 18),
                onPressed: onCopyPath,
              ),
            ],
            IconButton(
              tooltip: '安装到手机',
              icon: const Icon(Icons.phonelink_install_rounded, size: 18),
              onPressed: onInstall,
            ),
            IconButton(
              tooltip: '在文件管理器显示',
              icon: const Icon(Icons.folder_open_outlined, size: 18),
              onPressed: onReveal,
            ),
            IconButton(
              tooltip: '删除',
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: AppPalette.danger.withOpacity(0.8),
              ),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}
