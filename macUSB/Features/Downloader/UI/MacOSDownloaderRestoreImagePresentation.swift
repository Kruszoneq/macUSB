import AppKit
import SwiftUI
import UniformTypeIdentifiers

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

    func chooseRestoreImageDestination(for entry: MacOSInstallerEntry) -> MacOSRestoreImageDestination? {
        let panel = NSSavePanel()
        panel.title = String(localized: "downloader.ipsw.picker.title", table: "Downloader")
        panel.message = String(localized: "downloader.ipsw.picker.message", table: "Downloader")
        panel.prompt = String(localized: "downloader.selection.download.action", table: "Downloader")
        panel.nameFieldStringValue = entry.sourceURL.lastPathComponent
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        if let contentType = UTType(filenameExtension: "ipsw") {
            panel.allowedContentTypes = [contentType]
        }

        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return MacOSRestoreImageDestination(
            url: url,
            replacesExistingFile: FileManager.default.fileExists(atPath: url.path)
        )
    }

    var restoreImageUsageInfoCard: some View {
        downloadSummaryInfoCard(
            title: String(localized: "downloader.ipsw.summary.usage.title", table: "Downloader"),
            message: String(localized: "downloader.ipsw.summary.usage.message", table: "Downloader")
        )
    }
}
