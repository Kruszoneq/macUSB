import AppKit
import SwiftUI

extension MacOSDownloaderWindowShellView {
    func presentDiskImageCollisionAlert(
        context: MacOSDiskImageCollisionContext
    ) -> Bool {
        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.alertStyle = .warning
        alert.messageText = String(localized: "downloader.disk_image.collision.title", table: "Downloader")
        alert.informativeText = String(
            format: String(localized: "downloader.disk_image.collision.message", table: "Downloader"),
            context.directoryURL.path,
            context.existingFileName,
            context.proposedFileName
        )
        alert.addButton(
            withTitle: String(localized: "downloader.disk_image.collision.continue", table: "Downloader")
        )
        let cancelButton = alert.addButton(
            withTitle: String(localized: "downloader.disk_image.collision.cancel", table: "Downloader")
        )
        cancelButton.keyEquivalent = "\u{1b}"
        return alert.runModal() == .alertFirstButtonReturn
    }

    func presentInsufficientDiskSpaceAlert(context: DiskSpaceAlertContext) {
        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.alertStyle = .warning

        switch context.diskImageLocation {
        case .systemVolume:
            alert.messageText = String(localized: "downloader.disk_image.space.system.title", table: "Downloader")
            alert.informativeText = String(
                format: isRestoreImageMode
                    ? String(localized: "downloader.ipsw.space.system.message", table: "Downloader")
                    : String(localized: "downloader.disk_image.space.system.message", table: "Downloader"),
                context.requiredMinimumText,
                context.availableText
            )
            alert.addButton(withTitle: returnToListButtonTitle)
        case .destinationVolume:
            alert.messageText = String(localized: "downloader.disk_image.space.destination.title", table: "Downloader")
            alert.informativeText = String(
                format: isRestoreImageMode
                    ? String(localized: "downloader.ipsw.space.destination.message", table: "Downloader")
                    : String(localized: "downloader.disk_image.space.destination.message", table: "Downloader"),
                context.requiredMinimumText,
                context.availableText
            )
            alert.addButton(withTitle: returnToListButtonTitle)
        case nil:
            alert.messageText = String(localized: "downloader.space.alert.title", table: "Downloader")
            alert.informativeText = String(
                format: String(localized: "downloader.space.alert.message", table: "Downloader"),
                context.requiredMinimumText,
                context.availableText
            )
            alert.addButton(withTitle: String(localized: "downloader.action.ok", table: "Downloader"))
        }

        alert.runModal()
        if context.diskImageLocation == nil {
            handleCloseRequest()
        }
    }

    func presentDiskImageFolderUnavailableAlert() {
        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.alertStyle = .warning
        alert.messageText = isRestoreImageMode
            ? String(localized: "downloader.ipsw.destination_unavailable.title", table: "Downloader")
            : String(localized: "downloader.disk_image.folder_unavailable.title", table: "Downloader")
        alert.informativeText = isRestoreImageMode
            ? String(localized: "downloader.ipsw.destination_unavailable.message", table: "Downloader")
            : String(localized: "downloader.disk_image.folder_unavailable.message", table: "Downloader")
        alert.addButton(withTitle: returnToListButtonTitle)
        alert.runModal()
    }

    private var returnToListButtonTitle: String {
        isRestoreImageMode
            ? String(localized: "downloader.ipsw.space.return", table: "Downloader")
            : String(localized: "downloader.disk_image.space.return", table: "Downloader")
    }

    func returnToInstallerListAfterDiskImagePreflight() {
        downloadFlowModel.stop()
        downloadFlowModel.resetState()
        withAnimation(MacUSBDesignTokens.stageTransitionAnimation) {
            activeDownloadEntry = nil
        }
    }
}
