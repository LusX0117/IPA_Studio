import 'dart:async';

class _ProgressSample {
  final int percent;
  final DateTime time;

  const _ProgressSample(this.percent, this.time);
}

/// 基于 ipatool `PROGRESS:<整数>` 百分比时间序列计算平滑下载速度。
///
/// ipatool 并行下载时会把 `.dl-*` 临时文件预分配到完整大小，
/// 或把分块写进 `.parts-*` 目录，因此读取磁盘文件大小无法反映真实下载量。
/// `PROGRESS` 是 ipatool 内部累计接收字节 / 总字节的百分比，
/// 用它在固定时间窗口内的增量计算速度才准确。
class DownloadSpeedMeter {
  static const _window = Duration(seconds: 2);
  static const _minSpan = Duration(milliseconds: 600);
  static const _stallAfter = Duration(seconds: 2);

  final int? _totalBytes;
  final void Function(double bytesPerSecond, int? estimatedBytes) _onUpdate;
  final List<_ProgressSample> _samples = <_ProgressSample>[];

  DownloadSpeedMeter({
    required int? totalBytes,
    required void Function(double bytesPerSecond, int? estimatedBytes) onUpdate,
  })  : _totalBytes = totalBytes,
        _onUpdate = onUpdate;

  /// 收到 ipatool 的进度百分比时调用，即使百分比未变化也要记录以保持时间戳新鲜。
  void record(int percent, DateTime now) {
    final value = percent.clamp(0, 100);
    if (_samples.isNotEmpty && value < _samples.last.percent) {
      // 校验失败重下等情况会重置进度，清空旧窗口避免负增量。
      _samples.clear();
      _onUpdate(0, _estimatedBytes(value));
    }
    _samples.add(_ProgressSample(value, now));
    _trim(now);
    _emit(now);
  }

  /// 定时调用：进度完全停止时把速度归零，避免一直显示旧速度。
  void tick(DateTime now) {
    _trim(now);
    _emit(now);
  }

  void _trim(DateTime now) {
    while (_samples.length > 1 &&
        now.difference(_samples.first.time) > _window) {
      _samples.removeAt(0);
    }
  }

  int? _estimatedBytes(int percent) {
    final total = _totalBytes;
    if (total == null || total <= 0) return null;
    return (total * (percent / 100)).round();
  }

  void _emit(DateTime now) {
    final total = _totalBytes;
    if (total == null || total <= 0 || _samples.isEmpty) {
      _onUpdate(0, null);
      return;
    }

    final latest = _samples.last;
    if (now.difference(latest.time) > _stallAfter) {
      _onUpdate(0, _estimatedBytes(latest.percent));
      return;
    }

    final oldest = _samples.first;
    final elapsed = now.difference(oldest.time).inMicroseconds / 1000000.0;
    final deltaPercent = latest.percent - oldest.percent;
    if (elapsed < _minSpan.inMicroseconds / 1000000.0 || deltaPercent <= 0) {
      // 窗口不足或本窗口暂无新字节：保留上一次速度，避免数值闪烁。
      return;
    }

    final speed = (total * (deltaPercent / 100.0)) / elapsed;
    _onUpdate(speed, _estimatedBytes(latest.percent));
  }
}
