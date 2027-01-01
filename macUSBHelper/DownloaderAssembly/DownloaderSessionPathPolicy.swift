import Darwin
import Foundation

/// Paths the helper accepts from downloader requests.
///
/// The app keeps each download session in `<user temp>/macUSB_temp/downloads/<session UUID>`,
/// with downloaded files in `payload` and an `output` folder. The helper works only with such a
/// session folder: a real directory (not a symbolic link) owned by the user of the XPC
/// connection, inside `/private/var/folders`. This keeps root operations, such as removing the
/// session, away from any other location.
enum DownloaderSessionPathPolicy {
    struct Violation: Error, CustomStringConvertible {
        let description: String
    }

    /// Checks a session folder and returns its canonical path.
    @discardableResult
    static func validateSessionRoot(_ url: URL, ownerUID: uid_t) throws -> String {
        let sessionURL = url.standardizedFileURL
        let name = sessionURL.lastPathComponent
        guard UUID(uuidString: name) != nil, name == name.lowercased() else {
            throw Violation(description: "session folder name \"\(name)\" is not a download session identifier")
        }
        let downloadsURL = sessionURL.deletingLastPathComponent()
        guard downloadsURL.lastPathComponent == "downloads",
              downloadsURL.deletingLastPathComponent().lastPathComponent == "macUSB_temp"
        else {
            throw Violation(description: "\(sessionURL.path) is not inside macUSB_temp/downloads")
        }

        var status = stat()
        guard lstat(sessionURL.path, &status) == 0 else {
            throw Violation(description: "cannot read \(sessionURL.path): \(String(cString: strerror(errno)))")
        }
        guard (status.st_mode & S_IFMT) == S_IFDIR else {
            throw Violation(description: "\(sessionURL.path) is not a directory (or is a symbolic link)")
        }
        guard status.st_uid == ownerUID else {
            throw Violation(description: "\(sessionURL.path) is owned by uid \(status.st_uid), expected \(ownerUID)")
        }

        // Foundation can shorten /private/var to /var; resolve with Darwin for one physical form.
        guard let resolved = realpath(sessionURL.path, nil) else {
            throw Violation(description: "cannot resolve \(sessionURL.path): \(String(cString: strerror(errno)))")
        }
        defer { free(resolved) }
        let canonical = String(cString: resolved)
        guard canonical.hasPrefix("/private/var/folders/"),
              canonical.hasSuffix("/macUSB_temp/downloads/\(name)")
        else {
            throw Violation(description: "\(sessionURL.path) resolves to \(canonical), outside the user's temporary downloads folder")
        }
        return canonical
    }

    /// Checks the paths of an assembly request: the output folder is `<session>/output` and the
    /// package lies in `<session>/payload`. Returns the canonical session path.
    static func validateAssemblyRequest(packagePath: String, outputDirectoryPath: String, ownerUID: uid_t) throws -> String {
        let outputURL = URL(fileURLWithPath: outputDirectoryPath, isDirectory: true).standardizedFileURL
        guard outputURL.lastPathComponent == "output" else {
            throw Violation(description: "output folder \(outputURL.path) is not the session's output folder")
        }
        let canonicalSession = try validateSessionRoot(outputURL.deletingLastPathComponent(), ownerUID: ownerUID)

        var outputStatus = stat()
        if lstat(outputURL.path, &outputStatus) == 0 {
            guard (outputStatus.st_mode & S_IFMT) == S_IFDIR else {
                throw Violation(description: "output folder \(outputURL.path) is not a directory (or is a symbolic link)")
            }
        }

        let packageURL = URL(fileURLWithPath: packagePath).standardizedFileURL
        guard let resolvedParent = realpath(packageURL.deletingLastPathComponent().path, nil) else {
            throw Violation(description: "cannot resolve the folder of \(packageURL.path): \(String(cString: strerror(errno)))")
        }
        defer { free(resolvedParent) }
        let canonicalParent = String(cString: resolvedParent)
        let payloadRoot = canonicalSession + "/payload"
        guard canonicalParent == payloadRoot || canonicalParent.hasPrefix(payloadRoot + "/") else {
            throw Violation(description: "\(packageURL.path) is not inside the session's payload folder")
        }
        return canonicalSession
    }
}

extension DownloaderAssemblyExecutor {
    /// Checks who sent the request and which files it names before any work starts.
    func validateRequestOrigin() throws {
        guard let connectionUID else {
            emitSecurityLog("Request rejected: the XPC connection did not report its user.", isError: true)
            throw DownloaderAssemblySecurityRejection(reason: "the requesting user could not be confirmed")
        }
        guard request.requesterUID == connectionUID else {
            emitSecurityLog("Request rejected: requester uid \(request.requesterUID) does not match the XPC connection uid \(connectionUID).", isError: true)
            throw DownloaderAssemblySecurityRejection(reason: "the requesting user does not match the connection")
        }
        let canonicalSession: String
        do {
            canonicalSession = try DownloaderSessionPathPolicy.validateAssemblyRequest(
                packagePath: request.packagePath,
                outputDirectoryPath: request.outputDirectoryPath,
                ownerUID: connectionUID
            )
        } catch {
            emitSecurityLog("Request rejected: \(error).", isError: true)
            throw DownloaderAssemblySecurityRejection(reason: "the request names files outside the download session")
        }
        emitSecurityLog("Request check passed: requester uid \(connectionUID) matches the XPC connection; session \(DiagnosticPath.name(canonicalSession)).")
    }
}
