import Foundation

/// File formats accepted by the standard source selection: the open panel, drag and drop,
/// and the downloader handoff. Manual raw-image writing has its own policy.
enum AnalysisSourceFilePolicy {
    static let supportedFileExtensions: Set<String> = ["dmg", "iso", "cdr", "app"]

    static func isSupported(_ url: URL) -> Bool {
        supportedFileExtensions.contains(url.pathExtension.lowercased())
    }
}
