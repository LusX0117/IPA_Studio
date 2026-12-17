import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/device_models.dart';
import '../services/device_client.dart';
import '../state/app_state.dart';
import '../state/app_state_devices.dart';
import '../theme/app_theme.dart';
import 'ui_kit.dart';

class DevicesPage extends StatelessWidget {
  const DevicesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final scheme = Theme.of(context).colorScheme;
    final device = state.selectedDevice;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: PageHeading(
            title: '设备与更新',
            subtitle: '读取手机已装应用，跨账号检查更新',
            icon: Icons.phonelink_rounded,
            actions: [
              OutlinedButton.icon(
                onPressed: state.isReadingDevice
                    ? null
                    : () async {
                        await state.scanDevices();
                        if (context.mounted && state.connectedDevices.isNotEmpty) {
                          _showConnectedDevices(context, state);
                        }
                      },
                icon: const Icon(Icons.phonelink_setup_rounded, size: 16),
                label: const Text('扫描设备'),
              ),
              if (device != null)
                OutlinedButton.icon(
                  onPressed: state.isReadingDevice
                      ? null
                      : state.refreshSelectedDevice,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('重新读取'),
                ),
            ],
          ),
        ),
        if (state.isReadingDevice || state.isCheckingUpdates)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
            child: Row(
              children: [
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    state.updateCheckProgress.isEmpty
                        ? '处理中…'
                        : state.updateCheckProgress,
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: state.deviceSnapshots.isEmpty
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Card(
                    child: EmptyState(
                      icon: Icons.phonelink_rounded,
                      title: '还没有设备快照',
                      message: '连接 iPhone 并信任此电脑，点击「扫描设备」后读取已安装应用。每台设备会单独保存。',
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  children: [
                    SectionLabel(
                      icon: Icons.devices_rounded,
                      text: '已保存的设备',
                      trailing: '${state.deviceSnapshots.length} 台',
                    ),
                    const SizedBox(height: 8),
                    for (final snapshot in state.deviceSnapshots)
                      _DeviceCard(
                        snapshot: snapshot,
                        selected: device?.udid == snapshot.udid,
                        onSelect: () => state.selectDevice(snapshot.udid),
                        onDelete: () => _confirmDeleteDevice(context, state, snapshot),
                      ),
                    if (device != null) ...[
                      const SizedBox(height: 18),
                      SectionLabel(
                        icon: Icons.apps_rounded,
                        text: '已安装应用',
                        trailing: '${device.apps.length} 个',
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FilledButton.icon(
                            onPressed: state.isCheckingUpdates || state.accounts.isEmpty
                                ? null
                                : () {
                                    state.checkDeviceUpdates();
                                    _showUpdateCandidates(context, state);
                                  },
                            icon: const Icon(Icons.system_update_rounded, size: 16),
                            label: const Text('检查更新'),
                          ),
                        ),
                      ),
                      if (device.apps.isEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text(
                              '没有读取到应用，请点击「重新读取」。',
                              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                            ),
                          ),
                        )
                      else
                        for (final app in device.apps) _InstalledAppCard(app: app),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  void _confirmDeleteDevice(
    BuildContext context,
    AppState state,
    DeviceSnapshot snapshot,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除设备快照'),
        content: Text('确定删除「${snapshot.name}」的已装应用快照吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppPalette.danger),
            onPressed: () {
              state.deleteDevice(snapshot.udid);
              Navigator.of(context).pop();
            },
            child: const Text('删除'),
          ),
        ],
      ),
    );
  }

  void _showConnectedDevices(BuildContext context, AppState state) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('连接的设备'),
        content: SizedBox(
          width: 420,
          child: state.connectedDevices.isEmpty
              ? const Text('没有连接设备。请用数据线连接 iPhone，解锁并信任此电脑后重新扫描。')
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final device in state.connectedDevices)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.phonelink_rounded),
                          title: Text(device.name),
                          subtitle: Text(
                            'iOS ${device.iosVersion.isEmpty ? '?' : device.iosVersion} · ${device.connection}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () {
                            Navigator.of(context).pop();
                            state.readInstalledApps(device);
                          },
                        ),
                      ),
                  ],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  void _showUpdateCandidates(BuildContext context, AppState state) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AnimatedBuilder(
        animation: state,
        builder: (context, _) {
          final checking = state.isCheckingUpdates;
          final progress = state.updateCheckProgress;
          return AlertDialog(
            title: Text(checking ? '正在检查更新' : '发现可用更新'),
            content: SizedBox(
              width: checking ? 360 : 560,
              child: checking
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              progress.isEmpty ? '正在检查更新…' : progress,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    )
                  : (state.updateCandidates.isEmpty
                      ? const Text('所有应用在各账号区服下都是最新版本，或暂未找到对应区服。')
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                TextButton(
                                  onPressed: () =>
                                      state.selectAllUpdateCandidates(true),
                                  child: const Text('全选'),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      state.selectAllUpdateCandidates(false),
                                  child: const Text('取消全选'),
                                ),
                                const Spacer(),
                                Text(
                                  '已选 ${state.selectedUpdateIds.length} / ${state.updateCandidates.length}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 360),
                              child: SingleChildScrollView(
                                child: Column(
                                  children: [
                                    for (final item in state.updateCandidates)
                                      _UpdateCandidateTile(
                                          item: item, state: state),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        )),
            ),
            actions: [
              TextButton.icon(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded, size: 16),
                label: const Text('关闭'),
              ),
              if (!checking)
                FilledButton.icon(
                  onPressed: state.selectedUpdateIds.isEmpty
                      ? null
                      : () {
                          state.downloadSelectedUpdates();
                          Navigator.of(context).pop();
                        },
                  icon: const Icon(Icons.download_rounded, size: 16),
                  label: const Text('下载选中项'),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  final DeviceSnapshot snapshot;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onDelete;

  const _DeviceCard({
    required this.snapshot,
    required this.selected,
    required this.onSelect,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          leading: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: selected
                  ? AppPalette.brandStart.withOpacity(0.12)
                  : scheme.surfaceVariant,
              borderRadius: BorderRadius.circular(AppRadii.md),
            ),
            child: Icon(
              Icons.smartphone_rounded,
              size: 19,
              color: selected ? AppPalette.brandStart : scheme.onSurfaceVariant,
            ),
          ),
          title: Text(
            snapshot.name,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            'iOS ${snapshot.iosVersion.isEmpty ? '?' : snapshot.iosVersion} · ${snapshot.connection} · ${snapshot.apps.length} 个应用',
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected)
                const InfoTag(text: '当前', icon: Icons.check_rounded),
              IconButton(
                tooltip: '删除快照',
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: AppPalette.danger.withOpacity(0.8),
                ),
                onPressed: onDelete,
              ),
            ],
          ),
          onTap: onSelect,
        ),
      ),
    );
  }
}

class _InstalledAppCard extends StatelessWidget {
  final InstalledApp app;

  const _InstalledAppCard({required this.app});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            children: [
              AppIconTile(name: app.name, seed: app.bundleId.length, size: 36),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      app.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      app.bundleId,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              InfoTag(
                text: app.version.isEmpty ? '?' : app.version,
                icon: Icons.label_outlined,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UpdateCandidateTile extends StatelessWidget {
  final UpdateCandidate item;
  final AppState state;

  const _UpdateCandidateTile({required this.item, required this.state});

  @override
  Widget build(BuildContext context) {
    final key = '${item.appId}-${item.accountId}';
    final selected = state.selectedUpdateIds.contains(key);
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: CheckboxListTile(
        value: selected,
        onChanged: (value) => state.toggleUpdateCandidate(key, value ?? false),
        secondary: AppIconTile(name: item.name, seed: item.appId.length, size: 38),
        title: Text(
          item.name,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '${item.accountDescription} · ${item.storefrontLabel}\n${item.installedVersion} → ${item.latestVersion}',
          style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
        ),
        isThreeLine: true,
      ),
    );
  }
}
