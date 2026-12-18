import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'ui_kit.dart';

/// 登录首轮未要求验证码时才出现；用户取消后可重新登录。
class TwoFactorDialog extends StatefulWidget {
  const TwoFactorDialog({super.key});

  @override
  State<TwoFactorDialog> createState() => _TwoFactorDialogState();
}

class _TwoFactorDialogState extends State<TwoFactorDialog> {
  final _code = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final state = context.read<AppState>();
    await state.submitTwoFactor(_code.text.trim());
    if (mounted && !state.twoFactorRequired) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final busy = state.isBusy;

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 12),
      contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(24, 8, 20, 20),
      title: const ModalHeader(
        icon: Icons.shield_outlined,
        title: '需要双重认证验证码',
        subtitle: '请输入 Apple ID 发送至受信任设备的 6 位验证码。',
      ),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 8),
            TextField(
              controller: _code,
              focusNode: _focus,
              enabled: !busy,
              keyboardType: TextInputType.number,
              maxLength: 8,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: '验证码',
                prefixIcon: Icon(Icons.pin_outlined, size: 17),
                counterText: '',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy
              ? null
              : () {
                  state.cancelTwoFactor();
                  Navigator.of(context).pop();
                },
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: busy || _code.text.trim().isEmpty ? null : _submit,
          child: busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('验证并登录'),
        ),
      ],
    );
  }
}
