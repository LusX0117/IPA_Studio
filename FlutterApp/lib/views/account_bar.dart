import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/account_info.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'account_manager_dialog.dart';
import 'login_dialog.dart';
import 'ui_kit.dart';

class AccountBar extends StatelessWidget {
  const AccountBar({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final scheme = Theme.of(context).colorScheme;
    final account = state.account;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: Border.all(color: scheme.outlineVariant.withOpacity(0.5)),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 560) {
              return _CompactAccountBar(state: state, account: account);
            }
            return Row(
              children: [
            if (state.isCheckingAuth) ...[
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 12),
              const Text('正在检查 Apple 账号登录状态…'),
            ] else if (account != null) ...[
              PopupMenuButton<String>(
                onSelected: (id) {
                  if (id == '__manage__') {
                    showDialog(
                      context: context,
                      builder: (_) => const AccountManagerDialog(),
                    );
                  } else {
                    state.switchAccount(id);
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: '__manage__',
                    child: Row(
                      children: [
                        Icon(Icons.manage_accounts_outlined, size: 18),
                        SizedBox(width: 10),
                        Text('管理账号'),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                  ...state.accounts.map(
                    (profile) => PopupMenuItem<String>(
                      value: profile.id,
                      child: Row(
                        children: [
                          Icon(
                            profile.id == state.activeAccountId
                                ? Icons.check_circle
                                : Icons.person_outline,
                            size: 18,
                            color: profile.id == state.activeAccountId
                                ? AppPalette.success
                                : null,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${profile.displayName} · ${profile.regionLabel}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                child: _Avatar(name: account.displayName),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text(
                        account.displayName,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 8),
                      InfoTag(
                        icon: Icons.check_circle_rounded,
                        text: '已登录',
                        color: AppPalette.success,
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    account.email ?? 'Apple 账号已连接',
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              if (account.storefront != null)
                InfoTag(
                  icon: Icons.storefront_outlined,
                  text: '商店 ${account.storefront!}',
                  color: AppPalette.cyan,
                ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: () => showDialog(
                  context: context,
                  builder: (_) => const AccountManagerDialog(),
                ),
                icon: const Icon(Icons.manage_accounts_outlined, size: 16),
                label: const Text('账号'),
              ),
            ] else ...[
              _Avatar(name: '?', inactive: true),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '尚未登录 Apple 账号',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '登录后即可搜索和下载应用',
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: () => showDialog(
                  context: context,
                  builder: (_) => const LoginDialog(),
                ),
                icon: const Icon(Icons.login_rounded, size: 16),
                label: const Text('登录账号'),
              ),
              if (state.accounts.isNotEmpty) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => showDialog(
                    context: context,
                    builder: (_) => const AccountManagerDialog(),
                  ),
                  icon: const Icon(Icons.manage_accounts_outlined, size: 16),
                  label: const Text('切换账号'),
                ),
              ],
            ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CompactAccountBar extends StatelessWidget {
  final AppState state;
  final AccountInfo? account;

  const _CompactAccountBar({
    required this.state,
    required this.account,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    if (state.isCheckingAuth) {
      return const Row(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: 12),
          Expanded(child: Text('正在检查账号登录状态…')),
        ],
      );
    }

    if (account == null) {
      return Row(
        children: [
          const _Avatar(name: '?', inactive: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '尚未登录',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                Text(
                  '登录后即可搜索',
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: () => showDialog(
              context: context,
              builder: (_) => const LoginDialog(),
            ),
            child: const Text('登录'),
          ),
        ],
      );
    }

    return Row(
      children: [
        _Avatar(name: account!.displayName),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                account!.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                account!.email ?? 'Apple 账号已连接',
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
        IconButton(
          tooltip: '账号管理',
          onPressed: () => showDialog(
            context: context,
            builder: (_) => const AccountManagerDialog(),
          ),
          icon: const Icon(Icons.manage_accounts_outlined),
        ),
      ],
    );
  }
}

class _Avatar extends StatelessWidget {
  final String name;
  final bool inactive;

  const _Avatar({required this.name, this.inactive = false});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        gradient: inactive ? null : AppPalette.brandGradient,
        color: inactive ? scheme.surfaceVariant : null,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: inactive
              ? scheme.outlineVariant.withOpacity(0.5)
              : Colors.white.withOpacity(0.2),
        ),
      ),
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: inactive ? scheme.onSurfaceVariant : Colors.white,
          ),
        ),
      ),
    );
  }
}
