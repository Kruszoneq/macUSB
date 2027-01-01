import Foundation

/// Where in the standard workflow `createinstallmedia` is checked.
enum HelperCreateInstallMediaCheckStage: String {
    case source
    case copy
    case preLaunch = "pre_launch"
}

/// Stops the standard workflow when `createinstallmedia` verification does not allow it to continue.
struct HelperCreateInstallMediaVerificationStop: Error {
    enum Outcome: String {
        /// Non-skippable verification error (changed hash, lost signature, unavailable hash).
        case failed
        /// The Apple signature was not recognized and analysis did not record consent.
        case autoCancelled = "auto_cancelled"
    }

    let outcome: Outcome
    let stage: HelperCreateInstallMediaCheckStage
    let reasons: [String]
    let afterFormatting: Bool

    var payload: HelperCreateInstallMediaVerificationResultPayload {
        HelperCreateInstallMediaVerificationResultPayload(
            outcome: outcome.rawValue,
            stage: stage.rawValue,
            reasons: reasons,
            afterFormatting: afterFormatting
        )
    }

    var diagnosticMessage: String {
        let kind = outcome == .failed ? "verification error" : "automatic cancellation"
        return "createinstallmedia \(kind) at stage \(stage.rawValue): \(reasons.joined(separator: ", "))."
    }
}

/// Verification state kept by the helper for one standard workflow run.
final class HelperCreateInstallMediaVerificationSession {
    let analysis: HelperCreateInstallMediaVerificationPayload?
    /// Reference SHA-256 every later value must match.
    private(set) var referenceSHA256: String?
    private(set) var referenceOrigin: String?
    /// Apple requirement rule that has been confirmed and must keep matching.
    private(set) var confirmedRule: CreateInstallMediaSignatureRule?
    private(set) var confirmedRuleOrigin: String?
    /// The file that will be executed was modified after the copy check.
    var executedFileModified = false

    init(analysis: HelperCreateInstallMediaVerificationPayload?) {
        self.analysis = analysis
        if let value = analysis?.analysisSHA256 {
            referenceSHA256 = value
            referenceOrigin = "analysis"
        }
        if let raw = analysis?.analysisSignatureRule,
           let rule = CreateInstallMediaSignatureRule(rawValue: raw) {
            confirmedRule = rule
            confirmedRuleOrigin = "analysis"
        }
    }

    /// Consent counts only when it is bound to the same SHA-256 that analysis reported
    /// (or to none, when analysis had no value). The reference check then covers it.
    var hasSignatureConsent: Bool {
        guard let analysis, analysis.consentToUnverifiedSignature else { return false }
        return analysis.consentSHA256 == analysis.analysisSHA256
    }

    func establishReference(_ value: String, origin: String) {
        referenceSHA256 = value
        referenceOrigin = origin
    }

    func confirm(_ rule: CreateInstallMediaSignatureRule, origin: String) {
        confirmedRule = rule
        confirmedRuleOrigin = origin
    }
}

extension HelperWorkflowExecutor {
    /// Checks `createinstallmedia` in the source application before it is copied or used.
    func verifyCreateInstallMediaSource(appURL: URL) throws {
        try verifyCreateInstallMedia(
            at: CreateInstallMediaVerifier.executableURL(inApplicationAt: appURL),
            stage: .source
        )
    }

    /// The real folder of the selected application, with every symbolic link in its path
    /// resolved. Falls back to `appURL` when it cannot be resolved, so the existing copy step
    /// reports a missing source as before.
    func physicalApplicationURL(for appURL: URL) -> URL {
        guard let resolved = realpath(appURL.path, nil) else { return appURL }
        defer { free(resolved) }
        let physical = URL(fileURLWithPath: String(cString: resolved), isDirectory: true)
        if physical.path != appURL.standardizedFileURL.path {
            emitCreateInstallMediaVerificationLog(
                "createinstallmedia verification [copy]: the selected application resolves to \(DiagnosticPath.name(physical)); the copy is made from that folder.",
                stageKey: "prepare_source"
            )
        }
        return physical
    }

    /// Stops the workflow when a symbolic link in the copy in the private work directory
    /// resolves outside the copied application. Runs right after the copy, before any check
    /// or modification of it. A failure to inspect the copy is reported like a failed copy.
    func verifyCopiedInstallerLinks(appURL: URL) throws {
        guard request.workflowKind == .standard else { return }
        let violations = try HelperWorkflowInstallerLinkPolicy.violations(inBundleAt: appURL)
        guard !violations.isEmpty else {
            emitCreateInstallMediaVerificationLog(
                "createinstallmedia verification [copy]: every symbolic link in the copy stays inside the application.",
                stageKey: "prepare_source"
            )
            return
        }
        for violation in violations {
            emitCreateInstallMediaVerificationLog(
                "createinstallmedia verification [copy]: symbolic link rejected: \(violation).",
                stageKey: "prepare_source"
            )
        }
        throw makeCreateInstallMediaVerificationStop(.failed, stage: .copy, reasons: ["link_outside_bundle"])
    }

    /// Checks the copied `createinstallmedia` before any local modification is applied.
    func verifyCreateInstallMediaCopy(appURL: URL, willBeModified: Bool) throws {
        try verifyCreateInstallMedia(
            at: CreateInstallMediaVerifier.executableURL(inApplicationAt: appURL),
            stage: .copy
        )
        if willBeModified {
            createInstallMediaVerificationSession?.executedFileModified = true
            emitCreateInstallMediaVerificationLog(
                "createinstallmedia verification [copy]: the copy will be modified by the existing workflow (Info.plist, quarantine, or ad-hoc signature); the pre-launch check is not applicable.",
                stageKey: "prepare_source"
            )
        }
    }

    /// Checks the executable right before the `createinstallmedia` process is launched.
    func verifyCreateInstallMediaBeforeLaunchIfNeeded(executablePath: String) throws {
        guard request.workflowKind == .standard else { return }
        if createInstallMediaVerificationSession?.executedFileModified == true {
            emitCreateInstallMediaVerificationLog(
                "createinstallmedia verification [pre_launch]: skipped because the executed copy was intentionally modified after the copy check.",
                stageKey: "createinstallmedia"
            )
            return
        }
        try verifyCreateInstallMedia(at: URL(fileURLWithPath: executablePath), stage: .preLaunch)
    }

    private func verifyCreateInstallMedia(at fileURL: URL, stage: HelperCreateInstallMediaCheckStage) throws {
        guard request.workflowKind == .standard else { return }
        let session: HelperCreateInstallMediaVerificationSession
        if let existing = createInstallMediaVerificationSession {
            session = existing
        } else {
            session = HelperCreateInstallMediaVerificationSession(analysis: request.createInstallMediaVerification)
            createInstallMediaVerificationSession = session
            if request.createInstallMediaVerification == nil {
                emitCreateInstallMediaVerificationLog(
                    "createinstallmedia verification: the request contains no analysis evidence; the helper's first SHA-256 becomes the reference and an unrecognized signature cancels the workflow.",
                    stage: stage
                )
            }
        }

        let tag = "createinstallmedia verification [\(stage.rawValue)]"
        emitCreateInstallMediaVerificationLog("\(tag) started: \(DiagnosticPath.name(fileURL))", stage: stage)

        let report = CreateInstallMediaVerifier.check(fileAt: fileURL)
        for line in report.diagnostics {
            emitCreateInstallMediaVerificationLog("\(tag): \(line)", stage: stage)
        }
        emitCreateInstallMediaVerificationLog(
            "\(tag): SHA-256 first=\(report.firstSHA256 ?? "unavailable"), second=\(report.secondSHA256 ?? "unavailable"); signature \(report.signature.diagnosticLabel) (createinstallmedia \(report.executableSignature.diagnosticLabel); bundled frameworks \(report.frameworks.diagnosticLabel); Resources code \(report.resourceCode.diagnosticLabel)).",
            stage: stage
        )

        var reasons: [String] = []

        if report.changedDuringCheck {
            reasons.append("changed_during_check")
        }
        if report.isSHA256Unavailable {
            reasons.append("sha256_unavailable")
            if let earlier = session.referenceSHA256 {
                emitCreateInstallMediaVerificationLog(
                    "\(tag): SHA-256 could not be computed after two attempts; last known value \(earlier) (from \(session.referenceOrigin ?? "unknown")).",
                    stage: stage
                )
            }
        }
        if let reference = session.referenceSHA256,
           report.availableSHA256Values.contains(where: { $0 != reference }) {
            reasons.append("sha256_mismatch")
            emitCreateInstallMediaVerificationLog(
                "\(tag): SHA-256 differs from the reference \(reference) (from \(session.referenceOrigin ?? "unknown")).",
                stage: stage
            )
        }
        if let confirmed = session.confirmedRule, report.signature.rule != confirmed {
            reasons.append("signature_lost")
            emitCreateInstallMediaVerificationLog(
                "\(tag): the Apple signature confirmed earlier (\(confirmed.diagnosticLabel), from \(session.confirmedRuleOrigin ?? "unknown")) is no longer satisfied; now \(report.signature.diagnosticLabel).",
                stage: stage
            )
        }

        if !reasons.isEmpty {
            if report.signature.rule == nil, session.confirmedRule == nil, !session.hasSignatureConsent {
                reasons.append("signature_not_recognized")
            }
            throw makeCreateInstallMediaVerificationStop(.failed, stage: stage, reasons: reasons)
        }

        guard report.signature.rule != nil || session.hasSignatureConsent else {
            throw makeCreateInstallMediaVerificationStop(
                .autoCancelled,
                stage: stage,
                reasons: ["signature_not_recognized", "no_analysis_consent"]
            )
        }

        if session.referenceSHA256 == nil, let value = report.confirmedSHA256 {
            session.establishReference(value, origin: "helper \(stage.rawValue)")
            emitCreateInstallMediaVerificationLog(
                "\(tag): SHA-256 \(value) stored as the reference for later checks.",
                stage: stage
            )
        } else if let reference = session.referenceSHA256 {
            emitCreateInstallMediaVerificationLog("\(tag): SHA-256 matches the reference \(reference).", stage: stage)
        }

        if let rule = report.signature.rule {
            if session.confirmedRule == nil {
                session.confirm(rule, origin: "helper \(stage.rawValue)")
                emitCreateInstallMediaVerificationLog(
                    "\(tag): Apple signature confirmed (\(rule.diagnosticLabel)); later checks must satisfy the same rule.",
                    stage: stage
                )
            } else {
                emitCreateInstallMediaVerificationLog("\(tag): Apple signature still satisfies \(rule.diagnosticLabel).", stage: stage)
            }
            emitCreateInstallMediaVerificationLog("\(tag): passed.", stage: stage)
            return
        }

        if let consentSHA256 = session.analysis?.consentSHA256 {
            emitCreateInstallMediaVerificationLog(
                "\(tag): Apple signature not recognized; continuing based on the analysis consent bound to SHA-256 \(consentSHA256).",
                stage: stage
            )
        } else {
            emitCreateInstallMediaVerificationLog(
                "\(tag): Apple signature not recognized; continuing based on the analysis consent, which covered a file without confirmed integrity. The reference SHA-256 is \(session.referenceSHA256 ?? "unavailable").",
                stage: stage
            )
        }
    }

    private func makeCreateInstallMediaVerificationStop(
        _ outcome: HelperCreateInstallMediaVerificationStop.Outcome,
        stage: HelperCreateInstallMediaCheckStage,
        reasons: [String]
    ) -> HelperCreateInstallMediaVerificationStop {
        let stop = HelperCreateInstallMediaVerificationStop(
            outcome: outcome,
            stage: stage,
            reasons: reasons,
            afterFormatting: stage == .preLaunch && request.needsPreformat
        )
        emitCreateInstallMediaVerificationLog(stop.diagnosticMessage, stage: stage)
        return stop
    }

    private func emitCreateInstallMediaVerificationLog(_ message: String, stage: HelperCreateInstallMediaCheckStage) {
        emitCreateInstallMediaVerificationLog(message, stageKey: stage == .preLaunch ? "createinstallmedia" : "prepare_source")
    }

    private func emitCreateInstallMediaVerificationLog(_ message: String, stageKey: String) {
        HelperDiagnosticLogging.info(message, stage: .usb)
        let isPreLaunch = stageKey == "createinstallmedia"
        emitProgress(
            stageKey: stageKey,
            titleKey: isPreLaunch
                ? HelperWorkflowLocalizationKeys.createinstallmediaTitle
                : HelperWorkflowLocalizationKeys.prepareSourceTitle,
            percent: latestPercent,
            statusKey: isPreLaunch
                ? HelperWorkflowLocalizationKeys.createinstallmediaStatus
                : HelperWorkflowLocalizationKeys.prepareSourceStatus,
            logLine: message,
            shouldAdvancePercent: false
        )
    }
}
