import Foundation

enum FullDiskAccessStatus: String {
    case granted
    case denied
    case unknown

    var hasConfirmedAccess: Bool {
        self == .granted
    }
}

enum FullDiskAccessCheckTrigger: String {
    case startup
    case activation
    case installationSummary
    case downloader
    case settingsPanel
}

enum FullDiskAccessProbeOperation: String {
    case readFile
    case listDirectory
}

enum FullDiskAccessProbeSignal: String {
    case granted
    case denied
    case unknown
}

struct FullDiskAccessProbeResult {
    let signal: FullDiskAccessProbeSignal
}

struct FullDiskAccessEvaluation {
    let status: FullDiskAccessStatus
    let results: [FullDiskAccessProbeResult]
}
