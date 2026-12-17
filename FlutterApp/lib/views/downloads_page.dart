import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/download_task.dart';
import '../models/ipa_file.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'install_dialog.dart';
import 'ui_kit.dart';

/// 下载管理：并发下载、排队任务、失败重试与记录清理。
class DownloadsPage extends StatelessWidget {
  const DownloadsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final scheme = Theme.of(context).colorScheme;
    final tasks = state.downloadTasks;

    final running = state.runningDownloadCount;
    final queued = state.queuedDownloadCount;
    final completed = tasks
        .where((task) => task.status == DownloadStatus.completed)
        .length;
    final failed = tasks
        .where((task) => task.status == DownloadStatus.failed)
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: PageHeading(
            title: '下载管理',
            subtitle: '同时下载多个 IPA，其余任务自动排队',
            icon: Icons.download_rounded,
            actions: [
              OutlinedButton.icon(
                onPressed: state.openDownloadsFolder,
                icon: const Icon(Icons.folder_open_outlined, size: 16),
                label: const Text('打开目录'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: state.clearFinishedDownloads,
                icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                label: const Text('清空记录'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 20,
                    runSpacing: 8,
                    children: [
                      _Stat(label: '下载中', value: '$running', color: AppPalette.brandStart),
                      _Stat(label: '排队中', value: '$queued', color: AppPalette.warning),
                      _Stat(label: '已完成', value: '$completed', color: AppPalette.success),
                      _Stat(label: '失败', value: '$failed', color: AppPalette.danger),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Icon(Icons.speed_rounded, size: 16, color: scheme.onSurfaceVariant),
                      const SizedBox(width: 8),
                      Text(
                        '同时下载',
                        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(width: 14),
                      SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(value: 1, label: Text('1')),
                          ButtonSegment(value: 2, label: Text('2')),
                          ButtonSegment(value: 3, label: Text('3')),
                          ButtonSegment(value: 4, label: Text('4')),
                          ButtonSegment(value: 5, label: Text('5')),
                        ],
                        selected: {state.maxConcurrentDownloads},
                        onSelectionChanged: (values) {
                          if (values.isNotEmpty) {
                            state.setMaxConcurrentDownloads(values.first);
                          }
                        },
                      ),
                      const Spacer(),
                      Text(
                        '超出上限的任务自动排队',
                        style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        if (state.isInstalling || state.installStatus.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.phonelink_rounded,
                          size: 16,
                          color: AppPalette.brandStart,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            state.installStatus.isEmpty
                                ? '正在安装…'
                                : state.installStatus,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        if (state.isInstalling)
                          Text('${state.installPercent}%',
                              style: const TextStyle(fontSize: 11)),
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
            ),
          ),
        Expanded(
          child: tasks.isEmpty
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                  child: Card(
                    child: EmptyState(
                      icon: Icons.download_done_rounded,
                      title: '还没有下载任务',
                      message: '在「搜索与下载」里选择应用开始下载，任务会显示在这里。',
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                  itemCount: tasks.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) =>
                      _TaskCard(task: tasks[index], state: state),
                ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _Stat({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
        const SizedBox(width: 4),
        Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: scheme.onSurface)),
      ],
    );
  }
}

class _TaskCard extends StatelessWidget {
  final DownloadTask task;
  final AppState state;

  const _TaskCard({required this.task, required this.state});

  Color get _statusColor {
    switch (task.status) {
      case DownloadStatus.downloading:
        return AppPalette.brandStart;
      case DownloadStatus.queued:
        return AppPalette.warning;
      case DownloadStatus.completed:
        return AppPalette.success;
      case DownloadStatus.failed:
        return AppPalette.danger;
      case DownloadStatus.cancelled:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    gradient: AppPalette.tileGradient(task.app.appId),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.apps_rounded, size: 18, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.app.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'ID ${task.app.appId} · ${task.versionLabel}',
                        style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _statusColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                  child: Text(
                    task.statusText,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _statusColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.pill),
              child: LinearProgressIndicator(
                value: task.status == DownloadStatus.completed ? 1 : task.progress,
                minHeight: 6,
                backgroundColor: scheme.surfaceVariant,
                valueColor: AlwaysStoppedAnimation<Color>(_statusColor),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    task.message.isEmpty ? task.progressDescription : '${task.progressDescription} · ${task.message}',
                    style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (task.status == DownloadStatus.downloading)
                  Text(task.speedDescription, style: const TextStyle(fontSize: 11)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (task.isActive)
                  TextButton.icon(
                    onPressed: () => state.cancelDownload(task.id),
                    icon: const Icon(Icons.close_rounded, size: 15),
                    label: const Text('取消'),
                  ),
                if (task.status == DownloadStatus.failed ||
                    task.status == DownloadStatus.cancelled)
                  TextButton.icon(
                    onPressed: () => state.retryDownload(task.id),
                    icon: const Icon(Icons.replay_rounded, size: 15),
                    label: const Text('重试'),
                  ),
                if (task.status == DownloadStatus.completed && task.outputPath != null) ...[
                  TextButton.icon(
                    onPressed: () => showInstallDialog(
                      context,
                      filePath: task.outputPath!,
                      title: task.app.name,
                    ),
                    icon: const Icon(Icons.install_mobile_rounded, size: 15),
                    label: const Text('安装到手机'),
                  ),
                  TextButton.icon(
                    onPressed: () => state.revealInFileManager(IpaFile(task.outputPath!)),
                    icon: const Icon(Icons.folder_open_outlined, size: 15),
                    label: const Text('定位文件'),
                  ),
                ],
                IconButton(
                  tooltip: '移除记录',
                  onPressed: () => state.removeDownload(task.id),
                  icon: const Icon(Icons.delete_outline_rounded, size: 17),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
