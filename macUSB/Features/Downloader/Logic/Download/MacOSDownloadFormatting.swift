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
    /// Both values use the unit of the total size, with one fraction digit so the text stays stable.
    static func formatTransferStatus(downloadedBytes: Int64, totalBytes: Int64) -> String {
        let format: (Int64) -> String = totalBytes < 1_000_000_000
            ? { LocalizedValueFormatter.megabytes($0, fractionDigits: 1) }
            : { LocalizedValueFormatter.gigabytes($0, fractionDigits: 1) }
        return String(
            format: String(localized: "downloader.transfer.transferred.format", table: "Downloader"),
            format(downloadedBytes),
            format(totalBytes)
        )
    }

    static func formatTransferSpeed(_ megabytesPerSecond: Double) -> String {
        String(
            format: String(localized: "downloader.transfer.speed.value", table: "Downloader"),
            LocalizedValueFormatter.decimal(megabytesPerSecond, fractionDigits: 1)
        )
    }
}
