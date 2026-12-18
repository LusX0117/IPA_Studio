import '../services/formatting.dart';
import 'store_app.dart';
import 'version_option.dart';

enum DownloadStatus { queued, downloading, completed, failed, cancelled }

/// 安装阶段与下载阶段分开，便于在列表中分别显示。
enum InstallStatus { none, pending, installing, completed, failed }

class DownloadTask {
  static int _counter = 0;

  final String id;
  final StoreApp app;
  final VersionOption? version;
  /// 入队时快照的账号 id：排队期间切换账号不影响该任务的下载账号。
  final String? accountId;
  DownloadStatus status;
  int bytesWritten;
  int? totalBytes;
  /// ipatool 经 stderr 的 PROGRESS:<整数> 报告的真实进度（0-100）。
  int? reportedPercent;
  double speed;
  String message;
  String? outputPath;
  DateTime createdAt;
  DateTime? finishedAt;

  // 安装阶段（与下载阶段独立）
  InstallStatus installStatus = InstallStatus.none;
  String? installDeviceName;
  String? installDeviceUdid;
  String? installDeviceModel;
  bool installDeviceWifi = false;
  String? installError;
  DateTime? installedAt;
  /// 静默安装任务：失败只写日志，不弹错误提示。
  bool installSilent = false;

  DownloadTask({required this.app, this.version, this.accountId})
      : id = '${DateTime.now().microsecondsSinceEpoch}-${_counter++}',
        status = DownloadStatus.queued,
        bytesWritten = 0,
        speed = 0,
        message = '',
        createdAt = DateTime.now();

  double get progress {
    if (reportedPercent != null) return (reportedPercent! / 100).clamp(0, 1).toDouble();
    if (totalBytes == null || totalBytes! <= 0) return 0;
    return (bytesWritten / totalBytes!).clamp(0, 0.99).toDouble();
  }

  bool get isActive =>
      status == DownloadStatus.queued || status == DownloadStatus.downloading;

  bool get isFinished =>
      status == DownloadStatus.completed ||
      status == DownloadStatus.failed ||
      status == DownloadStatus.cancelled;

  String get progressDescription {
    if (reportedPercent != null) {
      if (totalBytes != null && totalBytes! > 0) {
        final written = formatBytes((totalBytes! * progress).round());
        return '$written / ${formatBytes(totalBytes!)} · ${(progress * 100).round()}%';
      }
      return '已下载 ${(progress * 100).round()}%';
    }
    final written = formatBytes(bytesWritten);
    if (totalBytes == null || totalBytes! <= 0) return written;
    return '$written / ${formatBytes(totalBytes!)} · ${(progress * 100).round()}%';
  }

  String get speedDescription => formatSpeed(speed);

  String get installStatusText {
    switch (installStatus) {
      case InstallStatus.none:
        return '';
      case InstallStatus.pending:
        return '等待安装';
      case InstallStatus.installing:
        return '正在安装';
      case InstallStatus.completed:
        return '安装完成';
      case InstallStatus.failed:
        return '安装失败';
    }
  }

  String get versionLabel => version?.displayVersion ?? app.resolvedVersionLabel;

  String get statusText {
    switch (status) {
      case DownloadStatus.queued:
        return '排队中';
      case DownloadStatus.downloading:
        return '下载中';
      case DownloadStatus.completed:
        return '已完成';
      case DownloadStatus.failed:
        return '失败';
      case DownloadStatus.cancelled:
        return '已取消';
    }
  }
}
