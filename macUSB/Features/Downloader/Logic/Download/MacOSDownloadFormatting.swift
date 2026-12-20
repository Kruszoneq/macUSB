import Foundation

enum MacOSDownloadDiskSpaceDiagnostics {
    static func describe(_ bytes: Int64) -> String {
        let gigabytes = Double(bytes) / 1_000_000_000
        let abbreviated = String(
            format: "%.2f GB",
            locale: Locale(identifier: "en_US_POSIX"),
            gigabytes
        )
        return "\(bytes) B (\(abbreviated))"
    }

    static func status(requiredBytes: Int64, availableBytes: Int64) -> String {
        availableBytes >= requiredBytes ? "OK" : "INSUFFICIENT SPACE"
    }
}

extension MontereyDownloadFlowModel {
    func formatTransferStatus(downloadedBytes: Int64, totalBytes: Int64) -> String {
        if totalBytes < 1_000_000_000 {
            let downloadedMB = Double(downloadedBytes) / 1_000_000
            let totalMB = Double(totalBytes) / 1_000_000
            return "\(formatDecimal(downloadedMB, fractionDigits: 1))MB/\(formatDecimal(totalMB, fractionDigits: 1))MB"
        }

        let downloadedGB = Double(downloadedBytes) / 1_000_000_000
        let totalGB = Double(totalBytes) / 1_000_000_000
        return "\(formatDecimal(downloadedGB, fractionDigits: 1))GB/\(formatDecimal(totalGB, fractionDigits: 1))GB"
    }

    /// Formats a remaining duration as `m:ss`, or `h:mm:ss` from one hour.
    func formatRemainingTime(_ seconds: TimeInterval) -> String {
        let totalSeconds = seconds.isFinite ? Int(max(0, seconds).rounded()) : 0
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let remainder = totalSeconds % 60
        let posix = Locale(identifier: "en_US_POSIX")
        if hours > 0 {
            return String(format: "%d:%02d:%02d", locale: posix, hours, minutes, remainder)
        }
        return String(format: "%d:%02d", locale: posix, minutes, remainder)
    }

    func formatDecimal(_ value: Double, fractionDigits: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.minimumFractionDigits = fractionDigits
        formatter.maximumFractionDigits = fractionDigits
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.\(fractionDigits)f", value)
    }
}
