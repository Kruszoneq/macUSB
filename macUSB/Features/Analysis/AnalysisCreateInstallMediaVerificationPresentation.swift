import SwiftUI
import AppKit

/// NSAlert shown right after analysis when `createinstallmedia` could not be fully verified.
/// The cancel action is the default button and also answers the Escape key.
@MainActor
enum AnalysisCreateInstallMediaAlertPresenter {
    static func present(
        _ request: MacOSCreateInstallMediaAnalysisAlertRequest,
        window: NSWindow?,
        isCurrent: @escaping () -> Bool,
        completion: @escaping (_ continueAnyway: Bool) -> Void
    ) {
        guard isCurrent() else { return }
        if let window, window.attachedSheet != nil {
            // Wait for an earlier analysis alert (for example the source-size fallback) to close.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                present(request, window: window, isCurrent: isCurrent, completion: completion)
            }
            return
        }

        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.alertStyle = .warning
        alert.messageText = String(localized: titleResource(for: request.kind))
        alert.informativeText = String(localized: messageResource(for: request.kind))

        let isDecision = request.kind != .fileChangedDuringCheck
        if isDecision {
            // No default button: the risky action must be chosen deliberately, and Escape cancels.
            let continueButton = alert.addButton(withTitle: String(localized: "analysis.macos.createinstallmedia.action.continue_anyway", table: "Analysis"))
            continueButton.keyEquivalent = ""
            continueButton.hasDestructiveAction = true
            let cancelButton = alert.addButton(withTitle: String(localized: "analysis.action.cancel", table: "Analysis"))
            cancelButton.keyEquivalent = "\u{1b}"
        } else {
            alert.addButton(withTitle: String(localized: "analysis.action.ok", table: "Analysis"))
        }

        let handleResponse: (NSApplication.ModalResponse) -> Void = { response in
            completion(isDecision && response == .alertFirstButtonReturn)
        }

        if let window {
            alert.beginSheetModal(for: window, completionHandler: handleResponse)
        } else {
            handleResponse(alert.runModal())
        }
    }

    private static func titleResource(for kind: MacOSCreateInstallMediaAnalysisAlertKind) -> LocalizedStringResource {
        switch kind {
        case .signatureNotRecognized, .bundledCodeNotRecognized, .signatureNotRecognizedAndSHA256Unavailable:
            return LocalizedStringResource("analysis.macos.createinstallmedia.signature_unrecognized.title", table: "Analysis")
        case .sha256Unavailable:
            return LocalizedStringResource("analysis.macos.createinstallmedia.sha256_unavailable.title", table: "Analysis")
        case .fileChangedDuringCheck:
            return LocalizedStringResource("analysis.macos.createinstallmedia.changed.title", table: "Analysis")
        }
    }

    private static func messageResource(for kind: MacOSCreateInstallMediaAnalysisAlertKind) -> LocalizedStringResource {
        switch kind {
        case .signatureNotRecognized:
            return LocalizedStringResource("analysis.macos.createinstallmedia.signature_unrecognized.message", table: "Analysis")
        case .bundledCodeNotRecognized:
            return LocalizedStringResource("analysis.macos.createinstallmedia.bundled_code_unrecognized.message", table: "Analysis")
        case .signatureNotRecognizedAndSHA256Unavailable:
            return LocalizedStringResource("analysis.macos.createinstallmedia.signature_and_sha256_unavailable.message", table: "Analysis")
        case .sha256Unavailable:
            return LocalizedStringResource("analysis.macos.createinstallmedia.sha256_unavailable.message", table: "Analysis")
        case .fileChangedDuringCheck:
            return LocalizedStringResource("analysis.macos.createinstallmedia.changed.message", table: "Analysis")
        }
    }
}

/// Warning card shown on the analysis screen when the source cannot continue after the
/// createinstallmedia decision.
struct AnalysisCreateInstallMediaVerificationCard: View {
    let changedDuringCheck: Bool
    let iconFont: Font

    var body: some View {
        StatusCard(tone: .warning, density: .compact) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(iconFont)
                    .foregroundColor(.orange)
                    .frame(width: MacUSBDesignTokens.iconColumnWidth)
                VStack(alignment: .leading, spacing: 3) {
                    Text(changedDuringCheck
                        ? LocalizedStringResource("analysis.macos.createinstallmedia.changed.title", table: "Analysis")
                        : LocalizedStringResource("analysis.macos.createinstallmedia.declined.title", table: "Analysis"))
                        .font(.headline)
                        .foregroundStyle(.macUSBStatusText(.warning))
                    Text(changedDuringCheck
                        ? LocalizedStringResource("analysis.macos.createinstallmedia.changed.message", table: "Analysis")
                        : LocalizedStringResource("analysis.macos.createinstallmedia.declined.description", table: "Analysis"))
                        .font(.subheadline)
                        .foregroundStyle(.macUSBStatusText(.warning))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
        }
        .transition(.opacity)
    }
}
