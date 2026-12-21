import AppKit
import UniformTypeIdentifiers

extension MacOSDownloaderWindowShellView {
    func chooseDownloadDestination(for entry: MacOSInstallerEntry) -> MacOSDownloadDestination? {
        let fileName = entry.isRestoreImage
            ? entry.sourceURL.lastPathComponent
            : MacOSDiskImageNamingPolicy.preferredFileName(for: entry)
        let panel = NSSavePanel()
        panel.title = entry.isRestoreImage
            ? String(localized: "downloader.ipsw.picker.title", table: "Downloader")
            : String(localized: "downloader.disk_image.picker.title", table: "Downloader")
        panel.message = entry.isRestoreImage
            ? String(localized: "downloader.ipsw.picker.message", table: "Downloader")
            : String(localized: "downloader.disk_image.picker.message", table: "Downloader")
        panel.prompt = String(localized: "downloader.selection.download.action", table: "Downloader")
        panel.nameFieldStringValue = fileName
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        if let contentType = UTType(filenameExtension: entry.isRestoreImage ? "ipsw" : "dmg") {
            panel.allowedContentTypes = [contentType]
        }

        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return MacOSDownloadDestination(
            url: url,
            replacesExistingFile: FileManager.default.fileExists(atPath: url.path)
        )
    }
}
