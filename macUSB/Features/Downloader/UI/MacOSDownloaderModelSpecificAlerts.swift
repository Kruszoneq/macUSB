import AppKit
import SwiftUI

extension MacOSDownloaderWindowShellView {
    func presentModelSpecificVersionAlert(for entry: MacOSInstallerEntry) -> Bool {
        let modelIdentifiers = entry.compatibleModelIDs.joined(separator: ", ")
        let messageFormat = entry.compatibleModelIDs.count == 1
            ? String(localized: "downloader.model_specific.warning.message.single", table: "Downloader")
            : String(localized: "downloader.model_specific.warning.message.multiple", table: "Downloader")

        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.alertStyle = .warning
        alert.messageText = String(localized: "downloader.model_specific.warning.title", table: "Downloader")
        alert.informativeText = String(format: messageFormat, modelIdentifiers)
        alert.addButton(
            withTitle: String(localized: "downloader.model_specific.warning.confirm", table: "Downloader")
        )
        let cancelButton = alert.addButton(
            withTitle: String(localized: "downloader.model_specific.warning.cancel", table: "Downloader")
        )
        cancelButton.keyEquivalent = "\u{1b}"
        return alert.runModal() == .alertFirstButtonReturn
    }
}
