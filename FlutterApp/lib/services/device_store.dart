import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/device_models.dart';

/// 按 UDID 保存每台手机的已安装应用快照，互不覆盖。
class DeviceStore {
  const DeviceStore();

  Future<Directory> _directory() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory('${support.path}${Platform.pathSeparator}Devices');
    if (!dir.existsSync()) await dir.create(recursive: true);
    return dir;
  }

  String _fileName(String udid) {
    final safe = udid.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return '$safe.json';
  }

  Future<void> save(DeviceSnapshot snapshot) async {
    final dir = await _directory();
    final file = File('${dir.path}${Platform.pathSeparator}${_fileName(snapshot.udid)}');
    await file.writeAsString(
      jsonEncode(snapshot.toJson()),
      flush: true,
    );
  }

  Future<DeviceSnapshot?> load(String udid) async {
    final dir = await _directory();
    final file = File('${dir.path}${Platform.pathSeparator}${_fileName(udid)}');
    if (!file.existsSync()) return null;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) {
        return DeviceSnapshot.fromJson(decoded);
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<List<DeviceSnapshot>> loadAll() async {
    final dir = await _directory();
    final snapshots = <DeviceSnapshot>[];
    for (final file in dir.listSync().whereType<File>()) {
      if (!file.path.toLowerCase().endsWith('.json')) continue;
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) {
          snapshots.add(DeviceSnapshot.fromJson(decoded));
        }
      } catch (_) {
        // 单个文件损坏不影响其他设备。
      }
    }
    snapshots.sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
    return snapshots;
  }

  Future<void> delete(String udid) async {
    final dir = await _directory();
    final file = File('${dir.path}${Platform.pathSeparator}${_fileName(udid)}');
    if (file.existsSync()) await file.delete();
  }
}
