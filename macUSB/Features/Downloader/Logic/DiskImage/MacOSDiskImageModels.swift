import Foundation

enum MacOSDiskImageSpaceLocation: Equatable {
    case systemVolume
    case destinationVolume
}

enum MacOSDiskImageStageStatus: Equatable {
    case preparing
    case creating
    case removingSource
    case completed
}

enum MacOSDiskImagePreflightError: Error, Equatable {
    case destinationUnavailable
    case capacityUnavailable
    case insufficientSpace(
        location: MacOSDiskImageSpaceLocation,
        requiredBytes: Int64,
        availableBytes: Int64
    )
}

enum MacOSDiskImageCreationOutcome: Equatable {
    case success(diskImageURL: URL)
    case partialSuccess(diskImageURL: URL, retainedInstallerURL: URL)
}

enum MacOSDiskImageCreationError: Error {
    case missingConfiguration
    case missingInstaller
    case missingSessionOutput
    case destinationUnavailable
    case stagingFailed(String)
    case processFailed(String)
    case invalidOutput
    case sourceRestoreFailed(String)
}

struct MacOSDiskImageProcessResult {
    let terminationStatus: Int32
    let standardOutput: String
    let standardError: String
}
