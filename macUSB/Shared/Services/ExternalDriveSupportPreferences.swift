import AppKit

/// Turns external hard drive support on only after confirmation and off immediately.
/// The setting lasts for the current session.
final class ExternalDriveSupportPreferences {
    static let shared = ExternalDriveSupportPreferences()

    private var isPresentingConfirmation = false

    private init() {}

    func setEnabled(_ enabled: Bool) {
        if !enabled {
            MenuState.shared.setExternalDrivesEnabled(false)
            return
        }
        guard !MenuState.shared.externalDrivesEnabled, !isPresentingConfirmation else { return }
        isPresentingConfirmation = true

        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.alertStyle = .informational
        alert.messageText = String(localized: "app.external_drives.enable.title", table: "App")
        alert.informativeText = String(localized: "app.external_drives.enable.message", table: "App")
        alert.addButton(withTitle: String(localized: "app.external_drives.enable.action", table: "App"))
        let cancelButton = alert.addButton(withTitle: String(localized: "app.action.cancel", table: "App"))
        cancelButton.keyEquivalent = "\u{1b}"

        let handleResponse: (NSApplication.ModalResponse) -> Void = { response in
            self.isPresentingConfirmation = false
            guard response == .alertFirstButtonReturn else { return }
            MenuState.shared.setExternalDrivesEnabled(true)
        }

        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            alert.beginSheetModal(for: window, completionHandler: handleResponse)
        } else {
            handleResponse(alert.runModal())
        }
    }
}
