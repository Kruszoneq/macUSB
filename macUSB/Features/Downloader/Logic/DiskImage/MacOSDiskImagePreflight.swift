import Foundation

struct MacOSDiskImagePreflight {
    let fileManager: FileManager
    let workflow: AppLogging.Workflow

    init(fileManager: FileManager = .default, workflow: AppLogging.Workflow) {
        self.fileManager = fileManager
        self.workflow = workflow
    }

    func verifyDiskImageDestination(
        _ destination: MacOSDownloadDestination,
        installerBytes: Int64
    ) throws {
        let destinationURL = destination.directoryURL
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: destinationURL.path, isDirectory: &isDirectory),
              isDirectory.boolValue,
              fileManager.isWritableFile(atPath: destinationURL.path)
        else {
            AppLogging.error(
                "DMG download space preflight: destination directory unavailable or not writable: \(DiagnosticPath.name(destinationURL)).",
                stage: .downloader, workflow: workflow
            )
            throw MacOSDiskImagePreflightError.destinationUnavailable
        }

        let systemVolume: VolumeSnapshot
        let destinationVolume: VolumeSnapshot
        do {
            systemVolume = try volumeSnapshot(for: fileManager.temporaryDirectory)
            destinationVolume = try volumeSnapshot(for: destinationURL)
        } catch {
            AppLogging.error(
                "DMG download space preflight: failed to read volume capacity: \(error.localizedDescription)",
                stage: .downloader, workflow: workflow
            )
            throw error
        }
        let systemRequiredBytes = scaledBytes(installerBytes, multiplier: 2.5)
        let diskImageRequiredBytes = scaledBytes(installerBytes, multiplier: 1.05)

        if systemVolume.identifier == destinationVolume.identifier {
            let combinedRequiredBytes = systemRequiredBytes + diskImageRequiredBytes
            logCapacityResult(
                location: "shared temporary and DMG volume",
                requiredBytes: combinedRequiredBytes,
                availableBytes: systemVolume.availableBytes,
                details: "temporary=\(MacOSDownloadDiskSpaceDiagnostics.describe(systemRequiredBytes)), DMG=\(MacOSDownloadDiskSpaceDiagnostics.describe(diskImageRequiredBytes))"
            )
            guard systemVolume.availableBytes >= combinedRequiredBytes else {
                throw MacOSDiskImagePreflightError.insufficientSpace(
                    location: .systemVolume,
                    requiredBytes: combinedRequiredBytes,
                    availableBytes: systemVolume.availableBytes
                )
            }
        } else {
            logCapacityResult(
                location: "temporary directory volume",
                requiredBytes: systemRequiredBytes,
                availableBytes: systemVolume.availableBytes
            )
            logCapacityResult(
                location: "DMG destination volume",
                requiredBytes: diskImageRequiredBytes,
                availableBytes: destinationVolume.availableBytes
            )
            guard systemVolume.availableBytes >= systemRequiredBytes else {
                throw MacOSDiskImagePreflightError.insufficientSpace(
                    location: .systemVolume,
                    requiredBytes: systemRequiredBytes,
                    availableBytes: systemVolume.availableBytes
                )
            }
            guard destinationVolume.availableBytes >= diskImageRequiredBytes else {
                throw MacOSDiskImagePreflightError.insufficientSpace(
                    location: .destinationVolume,
                    requiredBytes: diskImageRequiredBytes,
                    availableBytes: destinationVolume.availableBytes
                )
            }
        }

        AppLogging.info(
            "DMG download space preflight passed; planned file=\(DiagnosticPath.name(destination.url)).",
            stage: .downloader, workflow: workflow
        )
    }

    func scaledBytes(_ bytes: Int64, multiplier: Double) -> Int64 {
        Int64((Double(bytes) * multiplier).rounded(.up))
    }

    func logCapacityResult(
        location: String,
        requiredBytes: Int64,
        availableBytes: Int64,
        details: String? = nil
    ) {
        let detailSuffix = details.map { ", components=[\($0)]" } ?? ""
        AppLogging.info(
            "Download space preflight [\(location)]: required=\(MacOSDownloadDiskSpaceDiagnostics.describe(requiredBytes)), available=\(MacOSDownloadDiskSpaceDiagnostics.describe(availableBytes)), result=\(MacOSDownloadDiskSpaceDiagnostics.status(requiredBytes: requiredBytes, availableBytes: availableBytes))\(detailSuffix).",
            stage: .downloader, workflow: workflow
        )
    }

    func volumeSnapshot(for url: URL) throws -> VolumeSnapshot {
        let values = try url.resourceValues(forKeys: [
            .volumeIdentifierKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey
        ])
        guard let identifier = values.volumeIdentifier,
              let importantUsageCapacity = values.volumeAvailableCapacityForImportantUsage,
              let availableCapacity = values.volumeAvailableCapacity
        else {
            throw MacOSDiskImagePreflightError.capacityUnavailable
        }
        return VolumeSnapshot(
            identifier: String(describing: identifier),
            availableBytes: max(importantUsageCapacity, Int64(availableCapacity))
        )
    }

    struct VolumeSnapshot {
        let identifier: String
        let availableBytes: Int64
    }
}
