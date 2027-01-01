import Foundation
import AppKit

final class FullDiskAccessPermissionManager {
    static let shared = FullDiskAccessPermissionManager()
    private static let fullDiskAccessInfoPageURL = "https://macusb.app/pages/info/full_disk_access.html"

    private let probeQueue = DispatchQueue(label: "macUSB.permissions.fullDiskAccess", qos: .userInitiated)
    private var awaitingAppReactivationAfterSettingsOpen = false
    private var pendingStartupCompletion: (() -> Void)?

    private init() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAppDidBecomeActive),
            name: NSApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func refreshState(
        trigger: FullDiskAccessCheckTrigger,
        completion: ((FullDiskAccessStatus) -> Void)? = nil
    ) {
        probeQueue.async {
            let evaluation = self.evaluateFullDiskAccess(trigger: trigger)
            DispatchQueue.main.async {
                self.publish(evaluation.status)
                completion?(evaluation.status)
            }
        }
    }

    func handleStartupPromptIfNeeded(completion: @escaping () -> Void) {
        probeQueue.async {
            let evaluation = self.evaluateFullDiskAccess(trigger: .startup)
            DispatchQueue.main.async {
                self.publish(evaluation.status)
                guard !evaluation.status.hasConfirmedAccess else {
                    completion()
                    return
                }
                self.presentFullDiskAccessRequiredAlert(
                    window: NSApp.keyWindow ?? NSApp.mainWindow,
                    startupCompletion: completion
                )
            }
        }
    }

    /// Presents the startup Full Disk Access alert outside the startup sequence.
    func presentFullDiskAccessRequiredAlert() {
        presentFullDiskAccessRequiredAlert(
            window: NSApp.keyWindow ?? NSApp.mainWindow,
            startupCompletion: nil
        )
    }

    @discardableResult
    func openFullDiskAccessSettings(showFallbackAlertIfNeeded: Bool) -> Bool {
        let evaluation = evaluateFullDiskAccess(trigger: .settingsPanel)
        publish(evaluation.status)

        let fullDiskAccessSettingsURL =
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles"
        if let url = URL(string: fullDiskAccessSettingsURL), NSWorkspace.shared.open(url) {
            return true
        }

        let settingsBundleIDs = ["com.apple.systempreferences", "com.apple.SystemSettings"]
        for settingsBundleID in settingsBundleIDs {
            guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: settingsBundleID) else {
                continue
            }
            if showFallbackAlertIfNeeded {
                presentSettingsFallbackAlert()
            }
            return NSWorkspace.shared.open(appURL)
        }

        if showFallbackAlertIfNeeded {
            presentSettingsFallbackAlert()
        }
        return false
    }

    @objc
    private func handleAppDidBecomeActive() {
        guard awaitingAppReactivationAfterSettingsOpen else { return }
        finishPendingStartupContinuationIfNeeded()
    }

    private func evaluateFullDiskAccess(
        trigger: FullDiskAccessCheckTrigger
    ) -> FullDiskAccessEvaluation {
        AppLogging.info(
            "Full Disk Access check started: trigger=\(trigger.rawValue).",
            stage: .permissions
        )

        let evaluation = FullDiskAccessProbe.evaluate()
        for result in evaluation.results {
            let outcome = result.signal == .granted ? "succeeded" : "failed"
            AppLogging.info(
                "Full Disk Access probe: trigger=\(trigger.rawValue), read=\(outcome), " +
                "signal=\(result.signal.rawValue).",
                stage: .permissions
            )
        }

        AppLogging.info(
            "Full Disk Access check completed: trigger=\(trigger.rawValue), status=\(evaluation.status.rawValue).",
            stage: .permissions
        )
        return evaluation
    }

    private func publish(_ status: FullDiskAccessStatus) {
        let update = {
            MenuState.shared.hasFullDiskAccess = status.hasConfirmedAccess
        }
        if Thread.isMainThread {
            update()
        } else {
            DispatchQueue.main.sync(execute: update)
        }
    }

    private func presentFullDiskAccessRequiredAlert(
        window: NSWindow?,
        startupCompletion: (() -> Void)?
    ) {
        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.alertStyle = .informational
        alert.messageText = String(localized: "app.permissions.full_disk_access.required.title", table: "App")
        alert.informativeText = String(localized: "app.permissions.full_disk_access.required.message", table: "App")
        alert.addButton(withTitle: String(localized: "app.action.open_system_settings", table: "App"))
        alert.addButton(withTitle: String(localized: "app.action.not_now", table: "App"))
        alert.addButton(withTitle: String(localized: "app.action.learn_more", table: "App"))

        let handleResponse: (NSApplication.ModalResponse) -> Void = { response in
            if response == .alertThirdButtonReturn {
                self.openFullDiskAccessInfoPage()
                DispatchQueue.main.async {
                    self.presentFullDiskAccessRequiredAlert(
                        window: window,
                        startupCompletion: startupCompletion
                    )
                }
                return
            }

            if response == .alertFirstButtonReturn {
                let opened = self.openFullDiskAccessSettings(showFallbackAlertIfNeeded: true)
                if opened, let startupCompletion {
                    self.awaitingAppReactivationAfterSettingsOpen = true
                    self.pendingStartupCompletion = startupCompletion
                    self.scheduleFallbackContinuationIfAppStaysActive()
                } else {
                    startupCompletion?()
                }
                return
            }

            startupCompletion?()
        }

        if let window, window.isVisible {
            alert.beginSheetModal(for: window, completionHandler: handleResponse)
        } else {
            handleResponse(alert.runModal())
        }
    }

    private func openFullDiskAccessInfoPage() {
        guard let url = URL(string: Self.fullDiskAccessInfoPageURL) else { return }
        let opened = NSWorkspace.shared.open(url)
        AppLogging.info(
            "Full Disk Access info page requested from the Full Disk Access alert: opened=\(opened).",
            stage: .permissions
        )
    }

    private func presentSettingsFallbackAlert() {
        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.alertStyle = .informational
        alert.messageText = String(localized: "app.permissions.full_disk_access.settings_fallback.title", table: "App")
        alert.informativeText = String(localized: "app.permissions.full_disk_access.settings_fallback.message", table: "App")
        alert.addButton(withTitle: String(localized: "app.action.ok", table: "App"))

        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            alert.beginSheetModal(for: window, completionHandler: nil)
        } else {
            alert.runModal()
        }
    }

    private func scheduleFallbackContinuationIfAppStaysActive() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            guard self.awaitingAppReactivationAfterSettingsOpen else { return }
            guard NSApp.isActive else { return }
            self.finishPendingStartupContinuationIfNeeded()
        }
    }

    private func finishPendingStartupContinuationIfNeeded() {
        awaitingAppReactivationAfterSettingsOpen = false
        let completion = pendingStartupCompletion
        pendingStartupCompletion = nil
        completion?()
    }
}
