import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/ipa_file.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'ui_kit.dart';

class DownloadCompleteDialog extends StatelessWidget {
  final IpaFile file;

  const DownloadCompleteDialog({super.key, required this.file});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final scheme = Theme.of(context).colorScheme;

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 12),
      contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(24, 8, 20, 20),
      title: const ModalHeader(
        icon: Icons.check_circle_rounded,
        title: '下载完成',
        subtitle: 'IPA 已保存到本地目录',
        color: AppPalette.success,
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceVariant.withOpacity(0.4),
                borderRadius: BorderRadius.circular(AppRadii.md),
              ),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      gradient: AppPalette.brandGradient,
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                    ),
                    child: const Icon(
                      Icons.inventory_2_outlined,
                      color: Colors.white,
                      size: 17,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SelectableText(
                      file.name,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (state.installStatus.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppPalette.brandStart.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(AppRadii.md),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.phonelink_rounded,
                            size: 15, color: AppPalette.brandStart),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            state.installStatus,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    if (state.isInstalling) ...[
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: state.installPercent / 100,
                        minHeight: 5,
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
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
              ],
            ),
          ],
        ),
      ),
      actions: [
        if (state.supportsShareSheet)
          OutlinedButton.icon(
            onPressed: () => state.shareFile(file),
            icon: const Icon(Icons.ios_share, size: 15),
            label: const Text('分享'),
          )
        else ...[
          OutlinedButton.icon(
            onPressed: () => state.openFile(file),
            icon: const Icon(Icons.open_in_new_rounded, size: 15),
            label: const Text('打开文件'),
          ),
          OutlinedButton.icon(
            onPressed: () => state.copyPath(file),
            icon: const Icon(Icons.copy_outlined, size: 15),
            label: const Text('复制路径'),
          ),
        ],
        OutlinedButton.icon(
          onPressed: () => state.revealInFileManager(file),
          icon: const Icon(Icons.folder_open_outlined, size: 15),
          label: const Text('定位文件'),
        ),
        FilledButton(
          onPressed: () {
            state.clearCompletedFile();
            Navigator.of(context).pop();
          },
          child: const Text('完成'),
        ),
      ],
    );
  }
}
