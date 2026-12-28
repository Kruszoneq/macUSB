import Foundation

extension UniversalInstallationView {
    /// Returns the catalog key for a failed Windows file copy. Full Disk Access is named only when
    /// it is not confirmed; otherwise a denied target uses the general copy message.
    func windowsCopyErrorKey(for result: HelperWorkflowResultPayload) -> String? {
        guard isWindowsWorkflow,
              !result.success,
              let errorMessage = result.errorMessage,
              let errorKey = HelperWindowsCopyErrorLocalizationKey(rawValue: errorMessage) else {
            return nil
        }
        if errorKey == .targetAccessDenied, MenuState.shared.hasFullDiskAccess {
            return HelperWindowsCopyErrorLocalizationKey.copyFailed.rawValue
        }
        return errorKey.rawValue
    }
}
