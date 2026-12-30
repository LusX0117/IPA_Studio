import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/download_task.dart';
import '../models/ipa_file.dart';
import '../state/app_state.dart';
import '../state/app_state_devices.dart';
import '../theme/app_theme.dart';
import 'ui_kit.dart';

/// 下载管理：下载中 / 已下载 / 安装中 / 安装完成 四个分页。
class DownloadsPage extends StatefulWidget {
  const DownloadsPage({super.key});

  @override
  State<DownloadsPage> createState() => _DownloadsPageState();
}

class _DownloadsPageState extends State<DownloadsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final Set<String> _selectedIds = <String>{};

  List<DownloadTask> _tasksForTab(List<DownloadTask> tasks, int index) {
    switch (index) {
      case 0:
        return tasks
            .where((task) => task.status != DownloadStatus.completed)
            .toList();
      case 1:
        return tasks
            .where((task) =>
                task.status == DownloadStatus.completed &&
                task.installStatus == InstallStatus.none)
            .toList();
      case 2:
        return tasks
            .where((task) =>
                task.installStatus == InstallStatus.pending ||
                task.installStatus == InstallStatus.installing)
            .toList();
      default:
        return tasks
            .where((task) =>
                task.installStatus == InstallStatus.completed ||
                task.installStatus == InstallStatus.failed)
            .toList();
    }
  }

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _tabs.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final scheme = Theme.of(context).colorScheme;
    final tasks = state.downloadTasks;
    final selectedTasks = tasks.where((t) => _selectedIds.contains(t.id)).toList();
    final installableSelected = selectedTasks
        .where((t) =>
            t.status == DownloadStatus.completed &&
            t.installStatus == InstallStatus.none &&
            t.outputPath != null)
        .length;

    final downloading =
        tasks.where((task) => task.status != DownloadStatus.completed).length;
    final downloaded = tasks
        .where((task) =>
            task.status == DownloadStatus.completed &&
            task.installStatus == InstallStatus.none)
        .length;
    final installing = tasks
        .where((task) =>
            task.installStatus == InstallStatus.pending ||
            task.installStatus == InstallStatus.installing)
        .length;
    final installed = tasks
        .where((task) =>
            task.installStatus == InstallStatus.completed ||
            task.installStatus == InstallStatus.failed)
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          child: PageHeading(
            title: '下载管理',
            subtitle: '下载与安装分开显示，支持多选批量处理；安装逐个排队执行',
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
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: TabBar(
            controller: _tabs,
            labelColor: AppPalette.brandStart,
            unselectedLabelColor:
                Theme.of(context).colorScheme.onSurfaceVariant,
            indicatorColor: AppPalette.brandStart,
            tabs: [
              Tab(text: '下载中 ($downloading)'),
              Tab(text: '已下载 ($downloaded)'),
              Tab(text: '安装中 ($installing)'),
              Tab(text: '安装完成 ($installed)'),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 2, 24, 8),
          child: Row(
            children: [
              TextButton.icon(
                onPressed: () => setState(() {
                  for (final task in _tasksForTab(tasks, _tabs.index)) {
                    _selectedIds.add(task.id);
                  }
                }),
                icon: const Icon(Icons.select_all_rounded, size: 15),
                label: const Text('全选本页'),
              ),
              TextButton.icon(
                onPressed: () => setState(() {
                  for (final task in _tasksForTab(tasks, _tabs.index)) {
                    _selectedIds.remove(task.id);
                  }
                }),
                icon: const Icon(Icons.deselect_rounded, size: 15),
                label: const Text('取消全选'),
              ),
              Text(
                '已选 ${selectedTasks.length}',
                style: TextStyle(
                    fontSize: 11, color: scheme.onSurfaceVariant),
              ),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: installableSelected == 0
                    ? null
                    : () async {
                        final ids = selectedTasks.map((t) => t.id).toList();
                        await state.installDownloads(ids);
                        if (mounted) {
                          setState(() => _selectedIds.removeAll(ids));
                        }
                      },
                icon: const Icon(Icons.install_mobile_rounded, size: 15),
                label: const Text('批量安装'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: selectedTasks.isEmpty
                    ? null
                    : () {
                        state.removeDownloads(selectedTasks.map((t) => t.id));
                        setState(() => _selectedIds.clear());
                      },
                icon: const Icon(Icons.delete_outline_rounded, size: 15),
                label: const Text('批量删除'),
              ),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _TaskList(
                state: state,
                selectedIds: _selectedIds,
                onSelectionChanged: (id, value) => setState(() {
                  if (value) {
                    _selectedIds.add(id);
                  } else {
                    _selectedIds.remove(id);
                  }
                }),
                tasks: tasks
                    .where((task) => task.status != DownloadStatus.completed)
                    .toList(),
                emptyTitle: '没有下载中的任务',
                emptyMessage: '在「搜索与下载」里选择应用开始下载。',
                downloadingTab: true,
              ),
              _TaskList(
                state: state,
                selectedIds: _selectedIds,
                onSelectionChanged: (id, value) => setState(() {
                  if (value) {
                    _selectedIds.add(id);
                  } else {
                    _selectedIds.remove(id);
                  }
                }),
                tasks: tasks
                    .where((task) =>
                        task.status == DownloadStatus.completed &&
                        task.installStatus == InstallStatus.none)
                    .toList(),
                emptyTitle: '没有待安装的文件',
                emptyMessage: '下载完成且未加入安装队列的 IPA 会显示在这里。',
                downloadingTab: false,
              ),
              _TaskList(
                state: state,
                selectedIds: _selectedIds,
                onSelectionChanged: (id, value) => setState(() {
                  if (value) {
                    _selectedIds.add(id);
                  } else {
                    _selectedIds.remove(id);
                  }
                }),
                tasks: tasks
                    .where((task) =>
                        task.installStatus == InstallStatus.pending ||
                        task.installStatus == InstallStatus.installing)
                    .toList(),
                emptyTitle: '没有安装中的任务',
                emptyMessage: '在已下载页点击「安装到手机」后会显示在这里。',
                downloadingTab: false,
              ),
              _TaskList(
                state: state,
                selectedIds: _selectedIds,
                onSelectionChanged: (id, value) => setState(() {
                  if (value) {
                    _selectedIds.add(id);
                  } else {
                    _selectedIds.remove(id);
                  }
                }),
                tasks: tasks
                    .where((task) =>
                        task.installStatus == InstallStatus.completed ||
                        task.installStatus == InstallStatus.failed)
                    .toList(),
                emptyTitle: '还没有安装记录',
                emptyMessage: '安装完成或失败的任务会显示在这里。',
                downloadingTab: false,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TaskList extends StatelessWidget {
  final AppState state;
  final Set<String> selectedIds;
  final void Function(String id, bool selected) onSelectionChanged;
  final List<DownloadTask> tasks;
  final String emptyTitle;
  final String emptyMessage;
  final bool downloadingTab;

  const _TaskList({
    required this.state,
    required this.selectedIds,
    required this.onSelectionChanged,
    required this.tasks,
    required this.emptyTitle,
    required this.emptyMessage,
    required this.downloadingTab,
  });

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
        child: Card(
          child: EmptyState(
            icon: Icons.inbox_rounded,
            title: emptyTitle,
            message: emptyMessage,
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
      itemCount: tasks.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) => _TaskCard(
        task: tasks[index],
        state: state,
        selected: selectedIds.contains(tasks[index].id),
        onSelectionChanged: (value) =>
            onSelectionChanged(tasks[index].id, value),
        downloadingTab: downloadingTab,
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  final DownloadTask task;
  final AppState state;
  final bool selected;
  final ValueChanged<bool> onSelectionChanged;
  final bool downloadingTab;

  const _TaskCard({
    required this.task,
    required this.state,
    required this.selected,
    required this.onSelectionChanged,
    required this.downloadingTab,
  });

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

  Color get _installColor {
    switch (task.installStatus) {
      case InstallStatus.pending:
        return AppPalette.warning;
      case InstallStatus.installing:
        return AppPalette.brandStart;
      case InstallStatus.completed:
        return AppPalette.success;
      case InstallStatus.failed:
        return AppPalette.danger;
      case InstallStatus.none:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final installing = task.installStatus == InstallStatus.installing;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Checkbox(
                  value: selected,
                  onChanged: (value) => onSelectionChanged(value ?? false),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                const SizedBox(width: 2),
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    gradient: AppPalette.tileGradient(task.app.appId),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.apps_rounded,
                      size: 18, color: Colors.white),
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
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'ID ${task.app.appId} · ${task.versionLabel}',
                        style: TextStyle(
                            fontSize: 11, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: _statusColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                  child: Text(
                    task.status == DownloadStatus.completed
                        ? '下载完成'
                        : task.statusText,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _statusColor),
                  ),
                ),
                if (task.installStatus != InstallStatus.none) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: _installColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (installing)
                          SizedBox(
                            width: 10,
                            height: 10,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(_installColor),
                            ),
                          ),
                        if (installing) const SizedBox(width: 5),
                        Text(
                          task.installStatusText,
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _installColor),
                        ),
                      ],
                    ),
                  ),
                ],
                const Spacer(),
                if (installing && task.installDeviceName != null)
                  Expanded(
                    child: Text(
                      task.installDeviceName!,
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 10, color: scheme.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (task.status == DownloadStatus.downloading)
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                      child: LinearProgressIndicator(
                        value: task.progress,
                        minHeight: 6,
                        backgroundColor: scheme.surfaceVariant,
                        valueColor: AlwaysStoppedAnimation<Color>(_statusColor),
                      ),
                    ),
                  ),
                  if (task.speedDescription.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    Text(
                      task.speedDescription,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _statusColor,
                      ),
                    ),
                  ],
                ],
              ),
            const SizedBox(height: 8),
            Text(
              task.status == DownloadStatus.completed
                  ? (task.installError ?? task.installStatusText)
                  : '${task.progressDescription} · ${task.message}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (downloadingTab && task.isActive)
                  TextButton.icon(
                    onPressed: () => state.cancelDownload(task.id),
                    icon: const Icon(Icons.close_rounded, size: 15),
                    label: const Text('取消'),
                  ),
                if (downloadingTab &&
                    (task.status == DownloadStatus.failed ||
                        task.status == DownloadStatus.cancelled))
                  TextButton.icon(
                    onPressed: () => state.retryDownload(task.id),
                    icon: const Icon(Icons.replay_rounded, size: 15),
                    label: const Text('重试'),
                  ),
                if (task.status == DownloadStatus.completed &&
                    task.installStatus == InstallStatus.none &&
                    task.outputPath != null)
                  TextButton.icon(
                    onPressed: () => state.installDownload(task.id),
                    icon: const Icon(Icons.install_mobile_rounded, size: 15),
                    label: const Text('安装到手机'),
                  ),
                if (task.installStatus == InstallStatus.failed)
                  TextButton.icon(
                    onPressed: () => state.retryInstall(task.id),
                    icon: const Icon(Icons.replay_rounded, size: 15),
                    label: const Text('重试安装'),
                  ),
                if (task.outputPath != null)
                  TextButton.icon(
                    onPressed: () =>
                        state.revealInFileManager(IpaFile(task.outputPath!)),
                    icon: const Icon(Icons.folder_open_outlined, size: 15),
                    label: const Text('定位文件'),
                  ),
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
