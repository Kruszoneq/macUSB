import SwiftUI

extension MacOSDownloaderWindowShellView {
    var isRestoreImageMode: Bool {
        logic.downloadKind == .restoreImage
    }

    func applySelectedDownloadKind() {
        guard selectedDownloadKind != logic.downloadKind else { return }
        MacOSDownloaderWindowManager.shared.downloadKind = selectedDownloadKind
        AppLogging.info(
            "Download type changed to \(selectedDownloadKind == .restoreImage ? "IPSW files" : "installers"). Reloading the system list.",
            stage: .downloader
        )
        logic.switchDownloadKind(to: selectedDownloadKind)
    }

    var restoreImageUsageInfoCard: some View {
        downloadSummaryInfoCard(
            title: String(localized: "downloader.ipsw.summary.usage.title", table: "Downloader"),
            message: String(localized: "downloader.ipsw.summary.usage.message", table: "Downloader")
        )
    }
}
