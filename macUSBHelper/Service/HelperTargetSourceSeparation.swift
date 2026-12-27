import Foundation

/// Helper-side check that a USB workflow request does not erase the disk storing its own source.
///
/// Analysis already keeps that disk out of the target list. The helper repeats the check at
/// admission with `USBSourceMediaProbe`, which also follows the backing file of a mounted disk
/// image, and refuses the request when any source path resolves to the target's whole media.
enum HelperTargetSourceSeparation {
    struct Rejection: Error, CustomStringConvertible {
        let description: String
    }

    /// Returns a short English description of the checked sources, or throws `Rejection`.
    static func validate(_ request: HelperWorkflowRequestPayload, target: USBTargetIdentity) throws -> String {
        let paths = sourcePaths(of: request)
        var unresolved: [String] = []
        for path in paths {
            let media = USBSourceMediaProbe.media(storing: URL(fileURLWithPath: path))
            unresolved += media.unresolvedPaths
            if media.identities.contains(target.id) || media.wholeDisks.contains(target.disk) {
                throw Rejection(description: "source \(DiagnosticPath.name(path)) is stored on target \(target.disk)")
            }
        }
        let unresolvedSummary = unresolved.isEmpty ? "none" : unresolved.map { DiagnosticPath.name($0) }.joined(separator: ", ")
        return "\(paths.count) source path(s) are not stored on \(target.disk), unresolved=\(unresolvedSummary)"
    }

    /// Every request path that the workflow reads source data from.
    private static func sourcePaths(of request: HelperWorkflowRequestPayload) -> [String] {
        var paths: [String] = []
        for path in [request.sourceAppPath, request.originalImagePath, request.windowsMountedSourcePath] {
            guard let path, !path.isEmpty, !paths.contains(path) else { continue }
            paths.append(path)
        }
        return paths
    }
}
