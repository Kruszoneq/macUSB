import AppKit
import SwiftUI

@MainActor
enum CreatorTargetAlert {
    static func waiting() {
        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.messageText = String(localized: "app.helper.xpc.response_timeout.message", table: "App")
        alert.informativeText = String(localized: "app.helper.xpc.connection_interrupted.message", table: "App")
        alert.addButton(withTitle: String(localized: "creator.action.continue", table: "Creator"))
        if let window = NSApp.mainWindow { alert.beginSheetModal(for: window) }
    }

    static func present() {
        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.messageText = String(localized: "creator.disconnected.title", table: "Creator")
        alert.informativeText = String(localized: "creator.disconnected.alert.description", table: "Creator")
        alert.alertStyle = .warning
        alert.addButton(withTitle: String(localized: "creator.action.continue", table: "Creator"))
        if let window = NSApp.mainWindow ?? NSApp.windows.first(where: { $0.canBecomeMain }) {
            if let sheet = window.attachedSheet { window.endSheet(sheet, returnCode: .abort) }
            alert.beginSheetModal(for: window)
        } else {
            alert.window.makeKeyAndOrderFront(nil)
        }
    }
}

extension UniversalInstallationView {
    func startUSBMonitoring() {
        guard let usbMonitor else { return }
        usbMonitor.observe { [weak usbMonitor] cause in
            DispatchQueue.main.async {
                guard let usbMonitor, usbMonitor === self.usbMonitor, rootIsActive,
                      !navigateToFinish, !isUSBDisconnectedLock else { return }
                isUSBDisconnectedLock = true
                logError("USB attempt \(usbMonitor.target.attempt) interrupted: \(cause.rawValue), stage=\(helperCurrentStageKey).")
                if awaitingUSBResult {
                    isCancelling = true
                    if let id = activeHelperWorkflowID { PrivilegedOperationClient.shared.invalidateTarget(id) }
                } else {
                    finishTargetLoss()
                }
                if cause != .transport { CreatorTargetAlert.present() }
            }
        }
    }

    func finishTargetLoss() {
        guard !awaitingUSBResult, !navigateToFinish else { return }
        isUSBDisconnectedLock = true
        stopHelperWriteSpeedMonitoring()
        finishWorkflowCleanupOperationIfNeeded()
        releaseUSBProcessSleepBlockIfNeeded()
        isProcessing = false
        isHelperWorking = false
        isCancelling = false
        helperOperationFailed = true
        didCancelCreation = false
        navigateToCreationProgress = true
        navigateToFinish = true
        finishUSBCreationOperationIfNeeded()
    }
}
