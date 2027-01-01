import Foundation

struct MacOSDownloadDestination {
    let url: URL
    let replacesExistingFile: Bool

    nonisolated var directoryURL: URL {
        url.deletingLastPathComponent()
    }

    nonisolated func moveIntoPlace(
        _ stagedURL: URL,
        fileManager: FileManager = .default
    ) throws -> URL {
        guard fileManager.fileExists(atPath: url.path) else {
            try fileManager.moveItem(at: stagedURL, to: url)
            return url
        }
        if replacesExistingFile {
            return try fileManager.replaceItemAt(url, withItemAt: stagedURL) ?? url
        }
        let availableURL = firstAvailableSuffixedURL(fileManager: fileManager)
        try fileManager.moveItem(at: stagedURL, to: availableURL)
        return availableURL
    }

    nonisolated private func firstAvailableSuffixedURL(fileManager: FileManager) -> URL {
        let fileExtension = url.pathExtension
        let stem = url.deletingPathExtension().lastPathComponent
        var suffix = 2

        while true {
            let candidateName = fileExtension.isEmpty
                ? "\(stem) (\(suffix))"
                : "\(stem) (\(suffix)).\(fileExtension)"
            let candidateURL = directoryURL.appendingPathComponent(candidateName)
            if !fileManager.fileExists(atPath: candidateURL.path) {
                return candidateURL
            }
            suffix += 1
        }
    }
}
