import Foundation

/// 基于 ipatool `PROGRESS:<整数>` 百分比时间序列计算平滑下载速度。
///
/// ipatool 并行下载时会把 `.dl-*` 临时文件预分配到完整大小，
/// 或把分块写进 `.parts-*` 目录，因此读取磁盘文件大小无法反映真实下载量。
/// `PROGRESS` 是 ipatool 内部累计接收字节 / 总字节的百分比，
/// 用它在固定时间窗口内的增量计算速度才准确。
@MainActor
final class DownloadSpeedMeter {
    private struct Sample {
        let percent: Int
        let time: Date
    }

    private let window: TimeInterval = 2.0
    private let minSpan: TimeInterval = 0.6
    private let stallAfter: TimeInterval = 2.0
    private let totalBytes: Int64?
    private let onUpdate: (Double, Int64?) -> Void
    private var samples: [Sample] = []

    init(totalBytes: Int64?, onUpdate: @escaping (Double, Int64?) -> Void) {
        self.totalBytes = totalBytes
        self.onUpdate = onUpdate
    }

    /// 收到 ipatool 的进度百分比时调用，即使百分比未变化也要记录以保持时间戳新鲜。
    func record(_ rawPercent: Int, at now: Date = Date()) {
        let value = min(100, max(0, rawPercent))
        if let last = samples.last, value < last.percent {
            // 校验失败重下等情况会重置进度，清空旧窗口避免负增量。
            samples.removeAll()
            onUpdate(0, estimatedBytes(value))
        }
        samples.append(Sample(percent: value, time: now))
        trim(now)
        emit(now)
    }

    /// 定时调用：进度完全停止时把速度归零，避免一直显示旧速度。
    func tick(_ now: Date = Date()) {
        trim(now)
        emit(now)
    }

    private func trim(_ now: Date) {
        while samples.count > 1, now.timeIntervalSince(samples[0].time) > window {
            samples.removeFirst()
        }
    }

    private func estimatedBytes(_ percent: Int) -> Int64? {
        guard let totalBytes, totalBytes > 0 else { return nil }
        return Int64(Double(totalBytes) * Double(percent) / 100.0)
    }

    private func emit(_ now: Date) {
        guard let totalBytes, totalBytes > 0, let latest = samples.last else {
            onUpdate(0, nil)
            return
        }
        if now.timeIntervalSince(latest.time) > stallAfter {
            onUpdate(0, estimatedBytes(latest.percent))
            return
        }
        let oldest = samples[0]
        let elapsed = now.timeIntervalSince(oldest.time)
        let deltaPercent = latest.percent - oldest.percent
        if elapsed < minSpan || deltaPercent <= 0 {
            // 窗口不足或本窗口暂无新字节：保留上一次速度，避免数值闪烁。
            return
        }
        let speed = (Double(totalBytes) * Double(deltaPercent) / 100.0) / elapsed
        onUpdate(speed, estimatedBytes(latest.percent))
    }
}
