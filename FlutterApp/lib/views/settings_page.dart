import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';

import '../models/app_settings.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'dependency_dialog.dart';
import 'ui_kit.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final settings = state.settings;
    final scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      children: [
        PageHeading(
          title: '设置',
          subtitle: '下载位置、命名规则与外观偏好',
          icon: Icons.tune_rounded,
        ),
        const SizedBox(height: 20),
        SectionCard(
          title: '下载目录',
          subtitle: 'IPA 文件保存位置',
          icon: Icons.folder_special_outlined,
          children: [
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceVariant.withOpacity(0.45),
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                    ),
                    child: SelectableText(
                      settings.outputDirectory.isEmpty
                          ? '尚未设置'
                          : settings.outputDirectory,
                      style: TextStyle(fontSize: 12, color: scheme.onSurface),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton(
                  onPressed: () async {
                    final path = await FilePicker.platform.getDirectoryPath();
                    if (path != null) await state.setOutputDirectory(path);
                  },
                  child: const Text('选择…'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: state.openDownloadsFolder,
                icon: const Icon(Icons.folder_open_outlined, size: 15),
                label: const Text('打开下载目录'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: '文件名规则',
          subtitle: '在 IPA 文件名中附加额外信息',
          icon: Icons.edit_outlined,
          children: [
            _SettingSwitch(
              title: '包含 App ID',
              value: settings.includeAppId,
              onChanged: (value) =>
                  state.updateSettings(includeAppId: value),
            ),
            _SettingSwitch(
              title: '包含最低 iOS 版本',
              value: settings.includeMinIos,
              onChanged: (value) =>
                  state.updateSettings(includeMinIos: value),
            ),
            _SettingSwitch(
              title: '包含 Apple 账号',
              value: settings.includeAccount,
              onChanged: (value) =>
                  state.updateSettings(includeAccount: value),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: '下载并发',
          subtitle: '同时进行的下载任务数，其余任务自动排队',
          icon: Icons.speed_rounded,
          children: [
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 1, label: Text('1')),
                ButtonSegment(value: 2, label: Text('2')),
                ButtonSegment(value: 3, label: Text('3')),
                ButtonSegment(value: 4, label: Text('4')),
                ButtonSegment(value: 5, label: Text('5')),
              ],
              selected: {settings.maxConcurrentDownloads},
              onSelectionChanged: (values) {
                if (values.isNotEmpty) {
                  state.setMaxConcurrentDownloads(values.first);
                }
              },
            ),
            const SizedBox(height: 12),
            Text(
              '下载完成后会静默检测 USB 有线设备：有设备则自动安装，没有则仅保留 IPA 文件。',
              style: TextStyle(
                fontSize: 11,
                color: scheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: '外观',
          subtitle: '主题会即时生效',
          icon: Icons.palette_outlined,
          children: [
            SegmentedButton<AppThemeMode>(
              segments: const [
                ButtonSegment(
                  value: AppThemeMode.system,
                  icon: Icon(Icons.brightness_auto_outlined, size: 16),
                  label: Text('跟随系统'),
                ),
                ButtonSegment(
                  value: AppThemeMode.light,
                  icon: Icon(Icons.light_mode_outlined, size: 16),
                  label: Text('浅色'),
                ),
                ButtonSegment(
                  value: AppThemeMode.dark,
                  icon: Icon(Icons.dark_mode_outlined, size: 16),
                  label: Text('深色'),
                ),
              ],
              selected: {settings.themeMode},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) {
                  state.setThemeMode(selection.first);
                }
              },
            ),
          ],
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: '运行环境',
          subtitle: '当前设备与下载引擎状态',
          icon: Icons.memory_outlined,
          children: [
            KeyValueRow(
              label: '系统代理',
              value: FutureBuilder<String?>(
                future: state.currentProxy(),
                builder: (context, snapshot) => Text(
                  snapshot.data ?? '未检测到',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ),
            ),
            KeyValueRow(
              label: '下载引擎',
              value: Text(
                state.engineDescription,
                style: TextStyle(
                  fontSize: 12,
                  color: state.enginePath == null
                      ? AppPalette.danger
                      : scheme.onSurfaceVariant,
                ),
              ),
            ),
            const KeyValueRow(
              label: '数据存储',
              value: Text(
                'Apple 凭据由 ipatool 管理；口令存于本机凭据存储',
                style: TextStyle(fontSize: 12),
              ),
            ),
            _DependencyStatusRow(),
          ],
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: '关于',
          subtitle: 'IPA Studio · Windows 桌面版',
          icon: Icons.info_outline_rounded,
          children: [
            Row(
              children: [
                const BrandMark(size: 38),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'IPA Studio',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'IPA Studio · Windows 桌面版',
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              '本项目由上游下载脚本衍生而来，Windows 桌面界面使用 Flutter 构建，'
              'macOS 由 SwiftUI 原生版承载，两者复用内置的 ipatool-cpp 下载引擎。'
              '界面与构建脚本主要由 AI 生成：Hy4Flash、MiniMax M4、Space Bunny。',
              style: TextStyle(
                fontSize: 12,
                color: scheme.onSurfaceVariant,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: const [
                InfoTag(text: 'Hy4Flash'),
                InfoTag(text: 'MiniMax M4'),
                InfoTag(text: 'Space Bunny'),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _DependencyStatusRow extends StatefulWidget {
  const _DependencyStatusRow();

  @override
  State<_DependencyStatusRow> createState() => _DependencyStatusRowState();
}

class _DependencyStatusRowState extends State<_DependencyStatusRow> {
  bool _checking = false;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final scheme = Theme.of(context).colorScheme;
    final status = state.dependencyStatus;
    final ready = status?.allReady ?? false;
    final label = status == null
        ? '未检测'
        : ready
            ? '已就绪'
            : '缺少依赖';
    final color = status == null
        ? scheme.onSurfaceVariant
        : ready
            ? AppPalette.success
            : AppPalette.danger;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 96,
                child: Text(
                  '有线安装依赖',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          if (status != null && !ready)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 96),
              child: Text(
                status.detail.isNotEmpty
                    ? status.detail
                    : '缺少 iTunes / Apple Mobile Device Support',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _checking
                    ? null
                    : () async {
                        setState(() => _checking = true);
                        await state.refreshDependencyStatus();
                        if (mounted) setState(() => _checking = false);
                      },
                icon: Icon(
                  _checking ? Icons.hourglass_top_rounded : Icons.refresh_rounded,
                  size: 15,
                ),
                label: Text(_checking ? '检测中…' : '重新检测'),
              ),
              const SizedBox(width: 10),
              TextButton.icon(
                onPressed: () => showDependencyDialog(context),
                icon: const Icon(Icons.help_outline_rounded, size: 15),
                label: const Text('查看说明'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SettingSwitch extends StatelessWidget {
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SettingSwitch({
    required this.title,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border(
          bottom: BorderSide(
            color: scheme.outlineVariant.withOpacity(0.35),
          ),
        ),
      ),
      child: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(
          title,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        ),
        value: value,
        onChanged: onChanged,
      ),
    );
  }
}
