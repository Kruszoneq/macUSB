import Foundation

extension HelperWorkflowExecutor {
    func runDiskutilPlistCommand(arguments: [String]) -> [String: Any]? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
        process.arguments = arguments

        let outputPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = FileHandle.nullDevice

        do {
            try launchChecked(process)
        } catch {
            return nil
        }

        let data = outputPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            return nil
        }

        return try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    }
    func extractWholeDiskName(from bsdName: String) throws -> String {
        guard let range = bsdName.range(of: #"^disk[0-9]+"#, options: .regularExpression) else {
            throw HelperExecutionError.invalidRequest("Nieprawidłowy identyfikator nośnika: \(bsdName)")
        }
        return String(bsdName[range])
    }
    func resolvePPCSourceArgument(from sourcePath: String) -> String {
        guard sourcePath.hasPrefix("/Volumes/") else {
            return sourcePath
        }

        guard let devicePath = resolveDevicePathForMountedVolume(sourcePath) else {
            return sourcePath
        }

        return devicePath
    }
    func resolveDevicePathForMountedVolume(_ volumePath: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
        process.arguments = ["info", "-plist", volumePath]
        let stdoutPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = FileHandle.nullDevice

        do {
            try launchChecked(process)
        } catch {
            return nil
        }
        let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            return nil
        }

        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let deviceIdentifier = plist["DeviceIdentifier"] as? String,
              deviceIdentifier.hasPrefix("disk") else {
            return nil
        }

        return "/dev/\(deviceIdentifier)"
    }
}
