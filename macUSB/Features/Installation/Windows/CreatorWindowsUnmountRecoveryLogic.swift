import Foundation
import AppKit
import SwiftUI

extension UniversalInstallationView {
    func shouldPromptWindowsForceUnmountAlert(for result: HelperWorkflowResultPayload) -> Bool {
        guard isWindowsWorkflow else { return false }
        guard !result.success else { return false }
        guard result.failedStage == "windows_prepare_target" else { return false }
        guard let message = result.errorMessage?.lowercased() else { return false }
        return message.contains("windows_unmount_force_prompt")
            || message.contains("windows_unmount_busy_prompt")
    }

    func makeWindowsForceUnmountRequest(from request: HelperWorkflowRequestPayload) -> HelperWorkflowRequestPayload {
        HelperWorkflowRequestPayload(
            workflowKind: request.workflowKind,
            systemName: request.systemName,
            sourceAppPath: request.sourceAppPath,
            originalImagePath: request.originalImagePath,
            tempWorkPath: request.tempWorkPath,
            targetVolumePath: request.targetVolumePath,
            targetBSDName: request.targetBSDName,
            targetLabel: request.targetLabel,
            needsPreformat: request.needsPreformat,
            isCatalina: request.isCatalina,
            isSierra: request.isSierra,
            needsCodesign: request.needsCodesign,
            requiresApplicationPathArg: request.requiresApplicationPathArg,
            requesterUID: request.requesterUID,
            linuxForceUnmount: request.linuxForceUnmount,
            windowsForceUnmount: true,
            windowsMountedSourcePath: request.windowsMountedSourcePath,
            windowsAutounattendConfiguration: request.windowsAutounattendConfiguration,
            windowsBootMode: request.windowsBootMode
        )
    }

    func showWindowsForceUnmountAlert(
        onForce: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.alertStyle = .warning
        alert.messageText = String(localized: "creator.unmount.alert.title", table: "Creator")
        alert.informativeText = String(localized: "creator.windows.unmount.alert.description", table: "Creator")
        // No default button: forcing the unmount may lose data, so it must be chosen deliberately.
        let forceButton = alert.addButton(withTitle: String(localized: "creator.action.force_unmount", table: "Creator"))
        forceButton.keyEquivalent = ""
        forceButton.hasDestructiveAction = true
        let cancelButton = alert.addButton(withTitle: String(localized: "creator.action.cancel", table: "Creator"))
        cancelButton.keyEquivalent = "\u{1b}"

        let completionHandler = { (response: NSApplication.ModalResponse) in
            guard self.usbMonitor?.check(original: true) == true else { return }
            if response == .alertFirstButtonReturn {
                onForce()
            } else {
                onCancel()
            }
        }

        if let window = NSApp.windows.first {
            alert.beginSheetModal(for: window, completionHandler: completionHandler)
        } else {
            let response = alert.runModal()
            completionHandler(response)
        }
    }

    func performWindowsUnmountDeclinedCleanupAndCancel() {
        helperCurrentStageKey = "windows_cleanup_temp"
        helperStageTitleKey = HelperWorkflowLocalizationKeys.windowsCleanupTempTitle
        helperStatusKey = HelperWorkflowLocalizationKeys.windowsCleanupTempStatus
        helperWriteSpeedText = "- MB/s"

        // Finish owns source detach and attempt-directory cleanup.
        completeCancellationFlow()
    }
}
