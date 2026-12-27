import Foundation

/// Rule the helper applies to a downloaded installer package before installing it as root.
///
/// `pkgutil --check-signature` exits with 0 for any package signed with a trusted certificate,
/// including Developer ID packages of other vendors. Apple installer packages are signed through
/// Apple's software update chain, for which `pkgutil` reports the status `signed Apple Software`.
/// The helper accepts only that status.
enum DownloaderPackageSignatureRule {
    static let requiredStatus = "signed Apple Software"

    struct Evaluation {
        let accepted: Bool
        let status: String?
        let certificateChain: [String]
        let exitCode: Int32
    }

    static func evaluate(exitCode: Int32, output: String) -> Evaluation {
        var status: String?
        var chain: [String] = []
        for rawLine in output.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if status == nil, line.hasPrefix("Status:") {
                status = line.dropFirst("Status:".count).trimmingCharacters(in: .whitespaces)
                continue
            }
            if let dot = line.firstIndex(of: "."),
               !line[..<dot].isEmpty,
               line[..<dot].allSatisfy(\.isNumber) {
                let name = line[line.index(after: dot)...].trimmingCharacters(in: .whitespaces)
                if !name.isEmpty {
                    chain.append(name)
                }
            }
        }
        return Evaluation(
            accepted: exitCode == 0 && status == requiredStatus,
            status: status,
            certificateChain: chain,
            exitCode: exitCode
        )
    }
}

extension DownloaderAssemblyExecutor {
    /// Checks that `packageURL`, a file the user cannot change, carries Apple's installer
    /// signature. Throws `DownloaderAssemblySecurityRejection` otherwise.
    func verifyApplePackageSignature(at packageURL: URL) throws {
        emitSecurityLog("Package signature check started: \(DiagnosticPath.name(packageURL)).")

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/pkgutil")
        process.arguments = ["--check-signature", packageURL.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        stateQueue.sync { activeProcess = process }
        defer { stateQueue.sync { activeProcess = nil } }

        do {
            try process.run()
        } catch {
            emitSecurityLog("Package signature check could not start pkgutil: \(error.localizedDescription)", isError: true)
            throw DownloaderAssemblySecurityRejection(reason: "the signature of \(packageURL.lastPathComponent) could not be checked")
        }
        let outputData = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        try throwIfCancelled()

        let output = String(data: outputData, encoding: .utf8) ?? ""
        let evaluation = DownloaderPackageSignatureRule.evaluate(exitCode: process.terminationStatus, output: output)
        let chain = evaluation.certificateChain.isEmpty ? "none" : evaluation.certificateChain.joined(separator: " > ")

        guard evaluation.accepted else {
            emitSecurityLog(
                "Package signature check failed: \(packageURL.lastPathComponent) (status: \(evaluation.status ?? "unknown"), exit \(evaluation.exitCode), chain: \(chain)); required status: \(DownloaderPackageSignatureRule.requiredStatus).",
                isError: true
            )
            throw DownloaderAssemblySecurityRejection(reason: "\(packageURL.lastPathComponent) is not signed by Apple")
        }
        emitSecurityLog("Package signature check passed: \(packageURL.lastPathComponent) (\(evaluation.status ?? ""); chain: \(chain)).")
    }
}
