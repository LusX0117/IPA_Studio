import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'dependency_dialog.dart';
import 'devices_page.dart';
import 'downloads_page.dart';
import 'files_page.dart';
import 'search_page.dart';
import 'settings_page.dart';
import 'two_factor_dialog.dart';
import 'ui_kit.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  String? _lastError;
  bool _twoFactorShown = false;
  bool _retryAccountShown = false;
  bool _dependencyShown = false;

  static const _navItems = [
    (icon: Icons.search_rounded, label: '搜索与下载'),
    (icon: Icons.download_rounded, label: '下载管理'),
    (icon: Icons.phonelink_rounded, label: '设备与更新'),
    (icon: Icons.folder_open_rounded, label: '本地 IPA'),
    (icon: Icons.tune_rounded, label: '设置'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppState>().initialize();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final scheme = Theme.of(context).colorScheme;

    _handleError(state.errorMessage);
    _handleTwoFactor(state.twoFactorRequired);
    _handleRetryAccount(state);
    _handleDependencySetup(state);

    final page = switch (_index) {
      1 => const DownloadsPage(),
      2 => const DevicesPage(),
      3 => const FilesPage(),
      4 => const SettingsPage(),
      _ => const SearchPage(),
    };

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 760;
          final sidebarWidth = compact ? 68.0 : 224.0;

          return Row(
            children: [
              Container(
                width: sidebarWidth,
                decoration: BoxDecoration(
                  color: scheme.surface,
                  border: Border(
                    right: BorderSide(
                      color: scheme.outlineVariant.withOpacity(0.5),
                    ),
                  ),
                ),
                child: SafeArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: compact
                            ? const EdgeInsets.fromLTRB(13, 18, 13, 22)
                            : const EdgeInsets.fromLTRB(20, 22, 20, 26),
                        child: compact
                            ? const Center(child: BrandMark(size: 42))
                            : Row(
                                children: [
                                  const BrandMark(size: 42),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'IPA Studio',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                            color: scheme.onSurface,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'App 下载管理',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                      ),
                      if (!compact) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    child: Text(
                      '工作区',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: scheme.onSurfaceVariant.withOpacity(0.8),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                      ],
                  for (var i = 0; i < _navItems.length; i++)
                    _NavTile(
                      icon: _navItems[i].icon,
                      label: _navItems[i].label,
                      selected: _index == i,
                      compact: compact,
                      onTap: () => setState(() => _index = i),
                    ),
                  const Spacer(),
                  if (!compact)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: scheme.surfaceVariant.withOpacity(0.35),
                          borderRadius: BorderRadius.circular(AppRadii.md),
                          border: Border.all(
                            color: scheme.outlineVariant.withOpacity(0.4),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.bolt_rounded,
                                  size: 14,
                                  color: AppPalette.brandStart,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '本地工具 · 无需上传',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: scheme.onSurface,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '仅供娱乐与学习使用',
                              style: TextStyle(
                                fontSize: 10,
                                color: scheme.onSurfaceVariant
                                    .withOpacity(0.8),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            ),
              Expanded(child: page),
            ],
          );
        },
      ),
    );
  }

  void _handleError(String? error) {
    if (error == null) {
      _lastError = null;
      return;
    }
    if (error == _lastError) return;
    _lastError = error;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(error),
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.md),
            ),
            action: SnackBarAction(
              label: '知道了',
              onPressed: () => context.read<AppState>().clearError(),
            ),
          ),
        );
      context.read<AppState>().clearError();
    });
  }

  void _handleDependencySetup(AppState state) {
    if (!state.showDependencySetup || _dependencyShown) return;
    _dependencyShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDependencyDialog(context);
      state.dismissDependencySetup();
    });
  }

  void _handleRetryAccount(AppState state) {
    final taskId = state.retryAccountTaskId;
    if (taskId == null || _retryAccountShown || state.accounts.isEmpty) return;
    _retryAccountShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('切换下载账号'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '当前账号无法下载该应用（未购买、地区不可用或授权失败）。可以选择另一个账号重试。',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 6),
                Text(
                  state.retryAccountReason,
                  style: const TextStyle(fontSize: 11),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 14),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        for (final account in state.accounts)
                          Card(
                            child: ListTile(
                              leading: const Icon(Icons.account_circle_outlined),
                              title: Text(account.displayName),
                              subtitle: Text(
                                '区服 ${account.storefront?.toUpperCase() ?? '未知'}',
                              ),
                              onTap: () {
                                state.retryDownloadWithAccount(taskId, account.id);
                                Navigator.of(context).pop();
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
          ],
        ),
      ).whenComplete(() {
        _retryAccountShown = false;
        state.retryAccountTaskId = null;
        state.retryAccountReason = '';
      });
    });
  }

  void _handleTwoFactor(bool required) {
    if (!required || _twoFactorShown) return;
    _twoFactorShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const TwoFactorDialog(),
      ).whenComplete(() => _twoFactorShown = false);
    });
  }
}

class _NavTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  const _NavTile({
    required this.icon,
    required this.label,
    required this.selected,
    this.compact = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: Tooltip(
        message: compact ? label : '',
        child: Material(
          borderRadius: BorderRadius.circular(AppRadii.md),
          color: selected
              ? scheme.primary.withOpacity(0.11)
              : Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadii.md),
            onTap: onTap,
            child: Padding(
              padding: compact
                  ? const EdgeInsets.symmetric(horizontal: 8, vertical: 12)
                  : const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(
                mainAxisAlignment: compact
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color:
                        selected ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected ? scheme.primary : scheme.onSurface,
                        ),
                      ),
                    ),
                    if (selected)
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          gradient: AppPalette.brandGradient,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
