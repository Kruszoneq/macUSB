import Foundation

/// Watches `rsync` output during the Windows file copy. `rsync` reports a blocked target first and
/// then a second process adds a generic consequence, so the last line alone hides the cause.
struct HelperWorkflowWindowsCopyFailureDetector {
    private let targetErrorMarker: String
    private(set) var isTargetAccessDenied = false

    init(targetPath: String) {
        targetErrorMarker = "error: \(targetPath)/"
    }

    mutating func inspect(_ line: String) {
        guard !isTargetAccessDenied else { return }
        let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
        isTargetAccessDenied = trimmedLine.hasPrefix("rsync")
            && trimmedLine.contains(targetErrorMarker)
            && trimmedLine.hasSuffix("Operation not permitted")
    }

    var localizationKey: HelperWindowsCopyErrorLocalizationKey {
        isTargetAccessDenied ? .targetAccessDenied : .copyFailed
    }
}

extension HelperWorkflowExecutor {
    /// Runs the copy command and replaces its raw failure text with a localization key. The tool
    /// output and the exit code stay in the diagnostic log.
    func runWindowsCopyCommand(
        stage: WorkflowStage,
        executable: String,
        arguments: [String],
        targetPath: String
    ) throws {
        var detector = HelperWorkflowWindowsCopyFailureDetector(targetPath: targetPath)
        do {
            try runWindowsStreamingStageCommand(
                stage: stage,
                executable: executable,
                arguments: arguments,
                onOutputLine: { detector.inspect($0) }
            )
        } catch HelperExecutionError.failed(let failedStage, let exitCode, _) {
            emitProgress(
                stageKey: stage.key,
                titleKey: stage.titleKey,
                percent: latestPercent,
                statusKey: stage.statusKey,
                logLine: "Windows copy failed: exit=\(exitCode), reason=\(detector.isTargetAccessDenied ? "target access denied" : "other")",
                shouldAdvancePercent: false
            )
            throw HelperExecutionError.failed(
                stage: failedStage,
                exitCode: exitCode,
                description: detector.localizationKey.rawValue
            )
        }
    }
}
