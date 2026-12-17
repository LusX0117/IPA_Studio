import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/device_client.dart';
import '../state/app_state.dart';
import '../state/app_state_devices.dart';

/// 选择已连接设备并把 IPA 通过 USB / Wi-Fi 安装到手机。
Future<void> showInstallDialog(
  BuildContext context, {
  required String filePath,
  required String title,
}) async {
  final state = context.read<AppState>();
  await state.scanDevices();
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('安装到设备'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 6),
            const Text(
              '请使用原装数据线连接 iPhone 并点「信任此电脑」。App Store 正版 IPA 无需重签；设备需登录下载该包的 Apple ID。',
              style: TextStyle(fontSize: 11),
            ),
            if (state.installStatus.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(state.installStatus, style: const TextStyle(fontSize: 11)),
              if (state.isInstalling)
                LinearProgressIndicator(
                  value: state.installPercent / 100,
                  minHeight: 5,
                ),
            ],
            const SizedBox(height: 14),
            if (state.connectedDevices.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Text('没有发现已连接的设备。'),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final device in state.connectedDevices)
                        Card(
                          child: ListTile(
                            leading: Icon(
                              device.wifi
                                  ? Icons.wifi_rounded
                                  : Icons.usb_rounded,
                              size: 18,
                            ),
                            title: Text(device.name),
                            subtitle: Text(
                              'iOS ${device.iosVersion.isEmpty ? '?' : device.iosVersion} · ${device.connection} · ${_short(device.udid)}',
                            ),
                            onTap: () async {
                              final navigator = Navigator.of(context);
                              navigator.pop();
                              final ok = await state.installIpaToDevice(
                                device: device,
                                filePath: filePath,
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    ok ? '已安装到 ${device.name}' : '安装失败，请查看运行日志',
                                  ),
                                ),
                              );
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
        TextButton.icon(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close_rounded, size: 16),
          label: const Text('关闭'),
        ),
      ],
    ),
  );
}

String _short(String udid) => udid.length > 12 ? '${udid.substring(0, 12)}…' : udid;
