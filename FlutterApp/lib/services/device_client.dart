import 'dart:convert';
import 'dart:io';

import 'package:plist_parser/plist_parser.dart';

import '../models/device_models.dart';
import 'process_runner.dart';

/// 连接中的 iOS 设备（由 idevice_id / ideviceinfo 读取）。
class ConnectedDevice {
  final String udid;
  final String name;
  final String iosVersion;
  final String model;
  final bool wifi;

  const ConnectedDevice({
    required this.udid,
    required this.name,
    required this.iosVersion,
    required this.wifi,
    this.model = '',
  });

  String get connection => wifi ? 'Wi-Fi' : 'USB';

  /// 设备名 + 型号 + UDID 尾号，避免同名设备分不清。
  String get displayName {
    final parts = <String>[name];
    if (model.isNotEmpty) parts.add(model);
    parts.add(_tail);
    return parts.join(' · ');
  }

  String get _tail => udid.length > 8 ? udid.substring(udid.length - 8) : udid;
}

/// 封装 libimobiledevice 命令行工具，读取设备与已安装应用。
///
/// 三个工具随应用打包到 engine 目录，与 libimobiledevice.dll / libplist.dll
/// 同目录，Windows 会从可执行文件所在目录自动加载 DLL。
class DeviceClient {
  static const idExe = 'idevice_id.exe';
  static const infoExe = 'ideviceinfo.exe';
  static const installerExe = 'ideviceinstaller.exe';

  final ProcessRunner _runner;

  const DeviceClient({ProcessRunner runner = const ProcessRunner()})
      : _runner = runner;

  String? _engineDir(String? enginePath) {
    if (enginePath == null || enginePath.isEmpty) return null;
    return Directory(enginePath).parent.path;
  }

  String _tool(String? enginePath, String name) {
    final dir = _engineDir(enginePath);
    if (dir == null) return name;
    return '${dir}${Platform.pathSeparator}$name';
  }

  bool toolsAvailable(String? enginePath) {
    final dir = _engineDir(enginePath);
    if (dir == null) return false;
    for (final name in const [idExe, infoExe, installerExe]) {
      if (!File(_tool(enginePath, name)).existsSync()) return false;
    }
    return true;
  }

  /// 枚举 USB 与 Wi-Fi 设备。
  Future<List<ConnectedDevice>> listDevices(String? enginePath) async {
    final result = <ConnectedDevice>[];
    for (final wifi in [false, true]) {
      final flag = wifi ? '-n' : '-l';
      final ids = await _run(enginePath, idExe, [flag],
          timeout: const Duration(seconds: 20));
      if (ids == null) continue;
      for (final line in ids.stdout.split(RegExp(r'\r?\n'))) {
        final udid = line.trim();
        if (!_looksLikeUdid(udid)) continue;
        if (result.any((device) => device.udid == udid)) continue;
        final info = await _run(
          enginePath,
          infoExe,
          [..._networkArgs(wifi), '-u', udid],
          timeout: const Duration(seconds: 20),
        );
        var name = '';
        var version = '';
        var model = '';
        if (info != null && info.exitCode == 0) {
          name = _field(info.stdout, 'DeviceName');
          version = _field(info.stdout, 'ProductVersion');
          model = _field(info.stdout, 'ProductType');
        }
        result.add(ConnectedDevice(
          udid: udid,
          name: name.isEmpty ? _shortUdid(udid) : name,
          iosVersion: version,
          model: model,
          wifi: wifi,
        ));
      }
    }
    return result;
  }

  /// 读取某台设备的已安装应用列表。
  Future<List<InstalledApp>> installedApps(
    String? enginePath,
    ConnectedDevice device,
  ) async {
    const attributes = [
      'CFBundleIdentifier',
      'CFBundleShortVersionString',
      'CFBundleVersion',
      'CFBundleDisplayName',
      'iTunesMetadata',
      'IsPlaceholder',
    ];
    final args = <String>[
      ..._networkArgs(device.wifi),
      '--udid', device.udid,
      'list', '--user', '--xml',
    ];
    for (final attribute in attributes) {
      args.addAll(['--attribute', attribute]);
    }
    final result = await _run(
      enginePath,
      installerExe,
      args,
      timeout: const Duration(seconds: 90),
    );
    if (result == null || result.exitCode != 0 || result.stdout.trim().isEmpty) {
      return const [];
    }
    return _parseApps(result.stdout);
  }

  /// 通过 USB / Wi-Fi 安装 IPA 到指定设备（AFC 暂存 + installation_proxy）。
  /// 使用 App Store 正版 IPA 时无需重签；设备需登录下载该包的 Apple ID。
  Future<CommandResult> installIpa(
    String? enginePath,
    ConnectedDevice device,
    String ipaPath, {
    void Function(String message)? onLog,
    void Function(int percent)? onProgress,
  }) async {
    final args = <String>[
      ..._networkArgs(device.wifi),
      '--udid', device.udid,
      'install', ipaPath,
    ];
    final parser = _InstallProgressParser(onLog: onLog, onProgress: onProgress);
    final result = await _run(
      enginePath,
      installerExe,
      args,
      timeout: const Duration(minutes: 10),
      onStderrChunk: parser.feed,
    );
    parser.finish();
    if (result == null) {
      return const CommandResult(stdout: '', stderr: '无法启动安装工具', exitCode: -1);
    }
    return result;
  }

  Future<CommandResult?> _run(
    String? enginePath,
    String tool,
    List<String> args, {
    Duration? timeout,
    void Function(String chunk)? onStderrChunk,
  }) async {
    try {
      return await _runner.run(
        executable: _tool(enginePath, tool),
        arguments: args,
        timeout: timeout,
        onStderrChunk: onStderrChunk,
      );
    } catch (_) {
      return null;
    }
  }

  List<String> _networkArgs(bool wifi) => wifi ? const ['-n'] : const [];

  bool _looksLikeUdid(String value) =>
      RegExp(r'^[0-9A-Fa-f][0-9A-Fa-f-]{7,}$').hasMatch(value);

  String _shortUdid(String udid) =>
      udid.length > 12 ? udid.substring(0, 12) : udid;

  String _field(String text, String key) {
    final regex = RegExp('^\\s*$key:\\s*(.+?)\\s*\$', multiLine: true);
    return regex.firstMatch(text)?.group(1) ?? '';
  }

  /// 解析 ideviceinstaller 输出的 XML plist（array of dict）。
  List<InstalledApp> _parseApps(String xml) {
    final records = _parseDicts(xml);
    final apps = <InstalledApp>[];
    for (final record in records) {
      final bundleId = _text(record, 'CFBundleIdentifier').trim();
      if (bundleId.isEmpty) continue;
      var version = _text(record, 'CFBundleShortVersionString').trim();
      if (version.isEmpty) version = _text(record, 'CFBundleVersion').trim();
      var name = _text(record, 'CFBundleDisplayName').trim();
      if (name.isEmpty) name = bundleId;
      final metadata = _metadata(record);
      apps.add(InstalledApp(
        bundleId: bundleId,
        appId: _metadataId(metadata),
        name: name,
        version: version,
        buildVersion: _text(record, 'CFBundleVersion').trim(),
        installedAt: _installTime(metadata),
        ownerAccount: _ownerAccount(metadata),
      ));
    }
    return apps;
  }

  /// 解析 iTunesMetadata（<data> base64 的 binary plist，或 <dict>）。
  Map<String, dynamic> _metadata(Map<String, _PlistValue> record) {
    final metadata = record['iTunesMetadata'];
    if (metadata == null) return const {};
    if (metadata.dict != null) {
      return metadata.dict!.map(
        (key, value) => MapEntry(key, value.text),
      );
    }
    if (metadata.text.isEmpty) return const {};
    try {
      final bytes = base64.decode(metadata.text.replaceAll(RegExp(r'\s'), ''));
      final map = PlistParser().parseBytes(bytes);
      if (map is Map<String, dynamic>) return map;
    } catch (_) {
      // XML 形式交给下面的正则兜底。
    }
    return const {};
  }

  /// 从 iTunesMetadata 提取 App Store 的 numeric id。
  String _metadataId(Map<String, dynamic> metadata) {
    final raw = metadata['itemId']?.toString() ?? '';
    if (RegExp(r'^\d{6,}$').hasMatch(raw)) return raw;
    return '';
  }

  /// 从 iTunesMetadata 提取下载/购买账号（邮箱或数字 DSID，小写）。
  /// 常见路径：appleId、com.apple.iTunesStore.downloadInfo.accountInfo.AppleID、
  /// buyerEmail、DSPersonID / PurchaserID。
  String? _ownerAccount(Map<String, dynamic> metadata) {
    const emailKeys = {'appleid', 'buyeremail'};
    const dsidKeys = {'dspersonid', 'purchaserid'};
    String? email;
    String? dsid;
    void walk(Map<dynamic, dynamic> map) {
      map.forEach((key, value) {
        final lower = key.toString().toLowerCase();
        if (value is Map) {
          walk(value);
          return;
        }
        final text = value?.toString().trim().toLowerCase() ?? '';
        if (text.isEmpty) return;
        final isEmail = text.contains('@');
        final isDsid = RegExp(r'^\d{6,}$').hasMatch(text);
        if (emailKeys.contains(lower) && (isEmail || isDsid)) {
          email ??= text;
        } else if (dsidKeys.contains(lower) && isDsid) {
          dsid ??= text;
        }
      });
    }

    walk(metadata);
    return email ?? dsid;
  }

  /// 从 storeCohort 里解析安装时间，如 `date=1797576711000`（毫秒时间戳）。
  DateTime? _installTime(Map<String, dynamic> metadata) {
    final cohort = metadata['storeCohort']?.toString() ?? '';
    final match = RegExp(r'date=(\d{10,13})').firstMatch(cohort);
    if (match == null) return null;
    var value = int.tryParse(match.group(1) ?? '');
    if (value == null) return null;
    // 13 位为毫秒，10 位为秒。
    if (value >= 100000000000) value = value ~/ 1000;
    return DateTime.fromMillisecondsSinceEpoch(value * 1000);
  }

  String _text(Map<String, _PlistValue> record, String key) =>
      record[key]?.text ?? '';

  /// 极简 XML plist 解析：只处理 ideviceinstaller 输出的顶层 array/dict。
  List<Map<String, _PlistValue>> _parseDicts(String xml) {
    final tokens = _tokens(xml);
    final result = <Map<String, _PlistValue>>[];
    var i = 0;
    while (i < tokens.length) {
      if (tokens[i] == '<dict>' || tokens[i].startsWith('<dict ')) {
        final parsed = _readDict(tokens, i);
        result.add(parsed.values);
        i = parsed.next;
      } else {
        i++;
      }
    }
    return result;
  }

  _DictParse _readDict(List<String> tokens, int start) {
    final values = <String, _PlistValue>{};
    var i = start + 1;
    while (i < tokens.length && tokens[i] != '</dict>') {
      if (_isKeyOpen(tokens[i]) && i + 2 < tokens.length) {
        final key = _decodeXml(tokens[i + 1]);
        // 跳过 <key>、键名文本、</key>，从值开始读取。
        i += 3;
        final value = _readValue(tokens, i);
        values[key] = value.value;
        i = value.next;
      } else {
        i++;
      }
    }
    return _DictParse(values, i + 1);
  }

  _ValueParse _readValue(List<String> tokens, int start) {
    if (start >= tokens.length) return _ValueParse(const _PlistValue(''), start);
    final token = tokens[start];
    if (token == '<dict>' || token.startsWith('<dict ')) {
      final parsed = _readDict(tokens, start);
      return _ValueParse(_PlistValue('', dict: parsed.values), parsed.next);
    }
    if (token == '<array>' || token.startsWith('<array ')) {
      var i = start + 1;
      var depth = 1;
      while (i < tokens.length && depth > 0) {
        if (tokens[i] == '<array>' || tokens[i].startsWith('<array ')) depth++;
        if (tokens[i] == '</array>') depth--;
        i++;
      }
      return _ValueParse(const _PlistValue(''), i);
    }
    if (token == '<true/>') {
      return _ValueParse(const _PlistValue('true'), start + 1);
    }
    if (token == '<false/>') {
      return _ValueParse(const _PlistValue('false'), start + 1);
    }
    // <string>/<integer>/<data> 等：取开标签与对应闭标签之间的文本。
    if (token.startsWith('<') && !token.startsWith('</')) {
      final buffer = StringBuffer();
      var i = start + 1;
      while (i < tokens.length && !tokens[i].startsWith('</')) {
        buffer.write(_decodeXml(tokens[i]));
        i++;
      }
      return _ValueParse(_PlistValue(buffer.toString()), i + 1);
    }
    return _ValueParse(_PlistValue(_decodeXml(token)), start + 1);
  }

  bool _isKeyOpen(String token) =>
      token == '<key>' || token.startsWith('<key ');

  /// 把 XML 切成 `<tag>` 与文本片段，跳过声明、DOCTYPE 与注释。
  List<String> _tokens(String xml) {
    final result = <String>[];
    final regex = RegExp(r'(<[^>]+>|[^<]+)');
    for (final match in regex.allMatches(xml)) {
      final token = (match.group(0) ?? '').trim();
      if (token.isEmpty) continue;
      if (token.startsWith('<?') ||
          token.startsWith('<!') ||
          token.startsWith('<!--')) {
        continue;
      }
      result.add(token);
    }
    return result;
  }

  String _decodeXml(String raw) {
    var value = raw;
    if (value.startsWith('<') && value.endsWith('>')) {
      value = value.substring(1, value.length - 1);
    }
    return value
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .trim();
  }
}

class _PlistValue {
  final String text;
  final Map<String, _PlistValue>? dict;

  const _PlistValue(this.text, {this.dict});
}

class _DictParse {
  final Map<String, _PlistValue> values;
  final int next;

  const _DictParse(this.values, this.next);
}

class _ValueParse {
  final _PlistValue value;
  final int next;

  const _ValueParse(this.value, this.next);
}

/// ideviceinstaller 会把安装阶段写到 stderr，例如：
/// `Install: GeneratingApplicationMap (90%)` / `Install: InstallComplete (100%)`。
/// 这里逐块解析百分比，同时把最近一条有意义的状态回调给界面。
class _InstallProgressParser {
  final void Function(String message)? onLog;
  final void Function(int percent)? onProgress;
  String _buffer = '';
  int _lastPercent = -1;
  String _lastMessage = '';

  _InstallProgressParser({this.onLog, this.onProgress});

  void feed(String chunk) {
    _buffer += chunk;
    final lines = _buffer.split(RegExp(r'\r?\n'));
    if (lines.length > 1) {
      _buffer = lines.removeLast();
      for (final raw in lines) {
        final line = raw.trim();
        if (line.isEmpty) continue;
        if (line != _lastMessage) {
          _lastMessage = line;
          onLog?.call(line);
        }
        final match = RegExp(r'(\d{1,3})\s*%').firstMatch(line);
        if (match != null) {
          final value = int.tryParse(match.group(1) ?? '') ?? 0;
          final clamped = value.clamp(0, 100);
          if (clamped != _lastPercent) {
            _lastPercent = clamped;
            onProgress?.call(clamped);
          }
        }
      }
    }
  }

  void finish() {
    final line = _buffer.trim();
    if (line.isEmpty) return;
    if (line != _lastMessage) {
      _lastMessage = line;
      onLog?.call(line);
    }
    final match = RegExp(r'(\d{1,3})\s*%').firstMatch(line);
    if (match != null) {
      final value = int.tryParse(match.group(1) ?? '') ?? 0;
      final clamped = value.clamp(0, 100);
      if (clamped != _lastPercent) {
        _lastPercent = clamped;
        onProgress?.call(clamped);
      }
    }
  }
}
