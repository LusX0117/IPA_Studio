import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/store_app.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'account_bar.dart';
import 'log_panel.dart';
import 'ui_kit.dart';
import 'versions_dialog.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _searchController = TextEditingController();
  @override
  void initState() {
    super.initState();
    _searchController.text = context.read<AppState>().searchText;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AccountBar(),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const PageHeading(
                title: '搜索与下载',
                subtitle: '从 App Store 查找应用，选好版本后加入下载队列',
                icon: Icons.search_rounded,
              ),
              const SizedBox(height: 16),
              SectionCard(
                title: '查找应用',
                subtitle: '支持应用名称、App Store 链接或 App ID，多个用逗号分隔',
                icon: Icons.search_rounded,
                children: [_searchField(state)],
              ),
              if (state.isBusy) ...[
                const SizedBox(height: 10),
                _SearchingHint(text: state.busyTitle),
              ],
            ],
          ),
        ),
        Expanded(
          child: state.results.isEmpty
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Card(
                    child: EmptyState(
                      icon: Icons.apps_outlined,
                      title: '还没有搜索结果',
                      message: '输入应用名称、App Store 链接或 App ID，开始查找你要下载的应用。',
                    ),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                      child: SectionLabel(
                        icon: Icons.list_rounded,
                        text: '搜索结果',
                        trailing: '共 ${state.results.length} 个结果',
                      ),
                    ),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                        itemCount: state.results.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final app = state.results[index];
                          final selected = state.selectedIds.contains(app.appId);
                          return _AppCard(
                            app: app,
                            selected: selected,
                            canDownload: state.account != null && !state.isBusy,
                            onToggle: (value) =>
                                state.toggleSelection(app.appId, value ?? false),
                            onDownload: () => state.startDownload(app: app),
                            onVersions: () => showDialog(
                              context: context,
                              builder: (_) => VersionsDialog(app: app),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(AppRadii.md),
              border: Border.all(
                color: Theme.of(context)
                    .colorScheme
                    .outlineVariant
                    .withOpacity(0.5),
              ),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                InfoTag(
                  icon: Icons.checklist_rounded,
                  text: '已选 ${state.selectedIds.length} 个',
                ),
                FilledButton.icon(
                  onPressed: state.selectedIds.isEmpty ||
                          state.account == null ||
                          state.isBusy
                      ? null
                      : () => state.startDownloadSelected(),
                  icon: const Icon(Icons.download_rounded, size: 16),
                  label: const Text('下载选中最新版'),
                ),
                OutlinedButton(
                  onPressed: state.selectedIds.isEmpty
                      ? null
                      : () => state.clearSelection(),
                  child: const Text('清空选择'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 150, child: LogPanel()),
      ],
    );
  }

  Widget _searchField(AppState state) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final field = TextField(
          controller: _searchController,
          onChanged: (value) => state.searchText = value,
          onSubmitted: (_) => state.search(),
          decoration: InputDecoration(
            hintText: '输入名称、链接或 App ID',
            prefixIcon: const Icon(Icons.search_rounded, size: 19),
            suffixIcon: _searchController.text.isEmpty
                ? null
                : IconButton(
                    tooltip: '清空',
                    icon: const Icon(Icons.close_rounded, size: 16),
                    onPressed: () {
                      _searchController.clear();
                      state.searchText = '';
                      setState(() {});
                    },
                  ),
          ),
        );
        final button = FilledButton.icon(
          onPressed: state.isBusy ? null : () => state.search(),
          icon: const Icon(Icons.search_rounded, size: 16),
          label: const Text('搜索'),
        );

        if (constraints.maxWidth < 520) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              field,
              const SizedBox(height: 10),
              SizedBox(height: 40, child: button),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: field),
            const SizedBox(width: 12),
            button,
          ],
        );
      },
    );
  }
}

/// 搜索中的轻量提示：小转圈 + 文案，不占结果区空间。
class _SearchingHint extends StatelessWidget {
  final String text;

  const _SearchingHint({required this.text});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: scheme.primary.withOpacity(0.06),
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(color: scheme.primary.withOpacity(0.14)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 13,
            height: 13,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: scheme.primary,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            text.isEmpty ? '正在搜索…' : text,
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _AppCard extends StatelessWidget {
  final StoreApp app;
  final bool selected;
  final bool canDownload;
  final ValueChanged<bool?> onToggle;
  final VoidCallback onDownload;
  final VoidCallback onVersions;

  const _AppCard({
    required this.app,
    required this.selected,
    required this.canDownload,
    required this.onToggle,
    required this.onDownload,
    required this.onVersions,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final name = app.name;
    final appId = app.appId;
    final bundleId = app.bundleId;
    final version = app.version;

    final details = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        InfoTag(
          icon: Icons.numbers,
          text: 'ID $appId',
          color: scheme.onSurfaceVariant,
        ),
        if (bundleId.isNotEmpty)
          InfoTag(
            icon: Icons.badge_outlined,
            text: bundleId,
            color: scheme.onSurfaceVariant,
          ),
      ],
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 600;
            final appIdentity = Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Checkbox(
                  value: selected,
                  onChanged: onToggle,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                AppIconTile(name: name, seed: appId, size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 7),
                      details,
                    ],
                  ),
                ),
              ],
            );

            final actions = [
              InfoTag(
                icon: Icons.label_outlined,
                text: version.isEmpty ? '—' : version,
                color: AppPalette.cyan,
              ),
              OutlinedButton.icon(
                onPressed: onVersions,
                icon: const Icon(Icons.history_rounded, size: 15),
                label: const Text('选版本'),
              ),
              FilledButton.icon(
                onPressed: canDownload ? onDownload : null,
                icon: const Icon(Icons.download_rounded, size: 15),
                label: const Text('下载'),
              ),
            ];

            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  appIdentity,
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: actions,
                  ),
                ],
              );
            }

            return Row(
              children: [
                Expanded(child: appIdentity),
                const SizedBox(width: 12),
                ...[
                  actions[0],
                  const SizedBox(width: 14),
                  actions[1],
                  const SizedBox(width: 8),
                  actions[2],
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
