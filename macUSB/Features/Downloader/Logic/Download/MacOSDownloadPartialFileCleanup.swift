import Foundation

/// Locates and removes the partial transfer file that URLSession keeps in the temporary directory
/// when a download task stops with resume data. The temporary directory is shared with other
/// apps of the same user, so only the exact file named by the resume data is ever removed.
enum MacOSDownloadPartialFileCleanup {
    enum RemovalResult {
        case removed(fileName: String, bytes: Int64)
        case notFound
        case skipped(fileName: String, reason: String)
        case failed(fileName: String, error: Error)
    }

    private static let fileNamePrefix = "CFNetworkDownload_"
    private static let tempFileNameKey = "NSURLSessionResumeInfoTempFileName"

    /// The partial file name stored in resume data, or `nil` when the data names no usable file.
    static func partialFileName(in resumeData: Data) -> String? {
        guard let info = resumeInfo(from: resumeData),
              let fileName = info[tempFileNameKey] as? String,
              isAllowedFileName(fileName)
        else {
            return nil
        }
        return fileName
    }

    static func removePartialFile(
        named fileName: String,
        temporaryDirectory: URL = FileManager.default.temporaryDirectory
    ) -> RemovalResult {
        guard isAllowedFileName(fileName) else {
            return .skipped(fileName: fileName, reason: "name is not a URLSession partial file name")
        }

        let fileURL = temporaryDirectory.appendingPathComponent(fileName, isDirectory: false)
        let attributes: [FileAttributeKey: Any]
        do {
            // Does not follow symbolic links, so a link is reported as a link and left alone.
            attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return .notFound
        } catch {
            return .failed(fileName: fileName, error: error)
        }

        guard (attributes[.type] as? FileAttributeType) == .typeRegular else {
            return .skipped(fileName: fileName, reason: "not a regular file")
        }

        let bytes = (attributes[.size] as? NSNumber)?.int64Value ?? 0
        do {
            try FileManager.default.removeItem(at: fileURL)
            return .removed(fileName: fileName, bytes: bytes)
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            return .notFound
        } catch {
            return .failed(fileName: fileName, error: error)
        }
    }

    /// A single path component with the URLSession prefix, so the file lies directly in the temporary directory.
    private static func isAllowedFileName(_ fileName: String) -> Bool {
        fileName.hasPrefix(fileNamePrefix)
            && fileName.count > fileNamePrefix.count
            && !fileName.contains("/")
            && !fileName.contains("\0")
    }

    /// Resume data is a keyed archive of a dictionary on current systems and a plain property list on older ones.
    private static func resumeInfo(from resumeData: Data) -> [String: Any]? {
        guard let plist = try? PropertyListSerialization.propertyList(from: resumeData, format: nil) as? [String: Any] else {
            return nil
        }
        guard plist["$archiver"] != nil else {
            return plist
        }

        guard let unarchiver = try? NSKeyedUnarchiver(forReadingFrom: resumeData) else {
            return nil
        }
        // URLSession stores the dictionary under this literal key, not under `NSKeyedArchiveRootObjectKey` ("root");
        // the requests and the response inside it are stored as data.
        unarchiver.decodingFailurePolicy = .setErrorAndReturn
        let info = unarchiver.decodeObject(
            of: [NSDictionary.self, NSString.self, NSNumber.self, NSData.self, NSDate.self],
            forKey: "NSKeyedArchiveRootObjectKey"
        ) as? [String: Any]
        unarchiver.finishDecoding()
        return info
    }
}

extension MontereyDownloadFlowModel {
    /// Removes the partial file kept for `resumeData` unless `keptResumeData` may continue the same file.
    func discardPartialDownloadFile(
        of resumeData: Data?,
        keeping keptResumeData: Data? = nil,
        itemName: String
    ) {
        guard let resumeData else { return }
        guard let fileName = MacOSDownloadPartialFileCleanup.partialFileName(in: resumeData) else {
            AppLogging.error(
                "Partial download file of \(itemName) not removed: the resume data names no partial file.",
                stage: .downloader, workflow: loggingWorkflow
            )
            return
        }
        // Newer resume data that names no file, or this same file, may still need it for the next attempt.
        if let keptResumeData,
           (MacOSDownloadPartialFileCleanup.partialFileName(in: keptResumeData) ?? fileName) == fileName {
            return
        }

        switch MacOSDownloadPartialFileCleanup.removePartialFile(named: fileName) {
        case let .removed(fileName, bytes):
            AppLogging.info(
                "Partial download file of \(itemName) removed: \(fileName) (\(bytes) bytes).",
                stage: .downloader, workflow: loggingWorkflow
            )
        case .notFound:
            break
        case let .skipped(fileName, reason):
            AppLogging.error(
                "Partial download file of \(itemName) not removed: \(fileName) (\(reason)).",
                stage: .downloader, workflow: loggingWorkflow
            )
        case let .failed(fileName, error):
            AppLogging.error(
                "Partial download file of \(itemName) could not be removed: \(fileName): \(error.localizedDescription)",
                stage: .downloader, workflow: loggingWorkflow
            )
        }
    }
}
