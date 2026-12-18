import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/dependency_checker.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'ui_kit.dart';

/// 首次启动或手动触发的依赖引导弹窗。
/// 说明 Windows 有线安装所需的系统组件，并提供跳转官方安装说明。
void showDependencyDialog(BuildContext context) {
  final state = context.read<AppState>();
  final status = state.dependencyStatus;
  final scheme = Theme.of(context).colorScheme;

  showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Row(
        children: [
          Icon(Icons.usb_rounded, color: AppPalette.brandStart, size: 20),
          const SizedBox(width: 10),
          const Text('有线安装依赖'),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '检测到部分依赖未就绪。要把 IPA 安装到手机，需要以下组件：',
                style: TextStyle(fontSize: 13, color: scheme.onSurface, height: 1.5),
              ),
              const SizedBox(height: 14),
              _DependencyRow(
                ready: status?.toolsReady ?? false,
                title: '内置设备工具',
                detail: 'idevice_id / ideviceinfo / ideviceinstaller 及依赖 DLL，随软件自带，一般无需处理。',
              ),
              const SizedBox(height: 10),
              _DependencyRow(
                ready: status?.appleServiceReady ?? false,
                title: 'iTunes / Apple Mobile Device Support',
                detail: '提供 Apple Mobile Device Service（usbmuxd 通道），负责电脑与手机的通信。未安装会导致扫描不到设备或安装失败。',
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceVariant.withOpacity(0.5),
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '安装步骤',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '1. 打开下面的官方页面，下载并安装最新版 iTunes（Windows 版）。\n'
                      '2. 安装完成后重启本软件。\n'
                      '3. 用数据线连接手机，解锁并点「信任此电脑」。\n'
                      '4. 到「设置 → 运行环境」点「重新检测」确认状态。',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                        height: 1.6,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SelectableText(
                      DependencyChecker.itunesUrl,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppPalette.brandStart,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            state.openDependencyGuide();
          },
          child: const Text('打开官方安装页面'),
        ),
        TextButton(
          onPressed: () {
            state.refreshDependencyStatus();
          },
          child: const Text('重新检测'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('知道了'),
        ),
      ],
    ),
  );
}

class _DependencyRow extends StatelessWidget {
  final bool ready;
  final String title;
  final String detail;

  const _DependencyRow({
    required this.ready,
    required this.title,
    required this.detail,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = ready ? AppPalette.success : AppPalette.danger;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          ready ? Icons.check_circle_rounded : Icons.error_rounded,
          color: color,
          size: 18,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                detail,
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
