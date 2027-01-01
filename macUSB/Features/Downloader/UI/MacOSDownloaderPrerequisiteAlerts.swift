import AppKit
import ServiceManagement

extension MacOSDownloaderWindowShellView {
    func handlePrerequisiteWarningTap() {
        guard !prerequisiteController.isChecking else { return }

        prerequisiteController.refresh(trigger: .warningAction) { snapshot in
            guard snapshot.requiresWarning else {
                AppLogging.info(
                    "Downloader prerequisite warning is no longer current.",
                    stage: .downloader
                )
                return
            }
            presentDownloaderPrerequisiteAlert(for: snapshot)
        }
    }

    /// Helper readiness blocks downloading, so its alert takes priority. Missing Full Disk Access
    /// does not block downloading and reuses the app's startup Full Disk Access alert.
    func presentDownloaderPrerequisiteAlert(for snapshot: MacOSDownloaderPrerequisiteSnapshot) {
        switch snapshot.helperReadiness {
        case .requiresBackgroundApproval:
            presentBackgroundActivityAlert()
        case .unavailable:
            presentUnavailableHelperAlert()
        case .ready:
            guard !snapshot.hasFullDiskAccess else { return }
            FullDiskAccessPermissionManager.shared.presentFullDiskAccessRequiredAlert()
        }
    }

    private func presentBackgroundActivityAlert() {
        let alert = makePrerequisiteAlert(
            titleKey: "downloader.prerequisites.background_activity.title",
            messageKey: "downloader.prerequisites.background_activity.message"
        )
        alert.addButton(
            withTitle: String(localized: "downloader.prerequisites.background_activity.open", table: "Downloader")
        )
        alert.addButton(withTitle: String(localized: "downloader.action.not_now", table: "Downloader"))
        presentPrerequisiteAlert(alert) { response in
            guard response == .alertFirstButtonReturn else { return }
            SMAppService.openSystemSettingsLoginItems()
        }
    }

    private func presentUnavailableHelperAlert() {
        let alert = makePrerequisiteAlert(
            titleKey: "downloader.prerequisites.helper_unavailable.title",
            messageKey: "downloader.prerequisites.helper_unavailable.message"
        )
        alert.addButton(withTitle: String(localized: "downloader.action.ok", table: "Downloader"))
        presentPrerequisiteAlert(alert, completion: nil)
    }

    private func makePrerequisiteAlert(titleKey: String, messageKey: String) -> NSAlert {
        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.alertStyle = .warning
        alert.messageText = String(localized: String.LocalizationValue(titleKey), table: "Downloader")
        alert.informativeText = String(localized: String.LocalizationValue(messageKey), table: "Downloader")
        return alert
    }

    private func presentPrerequisiteAlert(
        _ alert: NSAlert,
        completion: ((NSApplication.ModalResponse) -> Void)?
    ) {
        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            alert.beginSheetModal(for: window) { response in
                completion?(response)
            }
        } else {
            let response = alert.runModal()
            completion?(response)
        }
    }
}
