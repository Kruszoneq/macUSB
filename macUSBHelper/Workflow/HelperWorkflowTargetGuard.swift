import Foundation
import Darwin

extension USBTargetMonitor {
    func validateRaw(_ fd: Int32, path: String) throws {
        var opened = stat()
        var node = stat()
        guard path == "/dev/r" + target.disk, fstat(fd, &opened) == 0,
              lstat(path, &node) == 0, (opened.st_mode & S_IFMT) == S_IFCHR,
              opened.st_rdev == node.st_rdev, opened.st_ino == node.st_ino,
              opened.st_dev == node.st_dev, check() else {
            invalidate(.identity)
            throw USBTargetLoss.identity
        }
    }
}

extension HelperWorkflowExecutor {
    func requireTarget(_ matches: Bool) throws {
        guard matches && monitor.check() else {
            monitor.invalidate(.identity)
            throw HelperExecutionError.cancelled
        }
    }

    func launchChecked(_ process: Process, allowManualCancellation: Bool = false) throws {
        guard monitor.check() else { throw HelperExecutionError.cancelled }
        try stateQueue.sync {
            guard monitor.loss == nil, !isCancelled || allowManualCancellation else {
                throw HelperExecutionError.cancelled
            }
            activeProcess = process
            do {
                guard try monitor.submit({ try process.run() }) else { throw HelperExecutionError.cancelled }
            }
            catch { activeProcess = nil; throw error }
        }
    }

    func waitForTargetChildren() {
        guard let group = stateQueue.sync(execute: { groupToDrain }) else { return }
        while kill(-group, 0) == 0 || errno == EPERM { Thread.sleep(forTimeInterval: 0.05) }
        stateQueue.sync { groupToDrain = nil }
    }

    func validateWindowsMount() throws {
        try throwIfCancelled()
        guard let path = windowsPreparedTargetVolumePath,
              let partition = windowsPreparedTargetPartitionBSDName else {
            try requireTarget(false)
            return
        }
        try requireTarget(monitor.target.mountedBSD(path) == partition)
    }

    func approvedArguments(_ stage: WorkflowStage) throws -> [String] {
        try throwIfCancelled()
        var arguments = stage.arguments
        let target = monitor.target
        switch stage.key {
        case "createinstallmedia", "restore", "ppc_restore":
            let option = stage.key == "createinstallmedia" ? "--volume" : "--target"
            guard let index = arguments.firstIndex(of: option), index + 1 < arguments.count else {
                throw HelperExecutionError.invalidRequest(stage.key)
            }
            if let volume = target.volume {
                try requireTarget(target.originalScope && arguments[index + 1] == volume.path)
            } else {
                arguments[index + 1] = try uniqueHFSVolume().path
            }
        case "catalina_cleanup", "catalina_copy", "catalina_xattr":
            let current = try uniqueHFSVolume()
            if let previous = catalinaVolume { try requireTarget(previous == current) }
            catalinaVolume = current
            arguments[arguments.count - 1] = current.path + "/Install macOS Catalina.app"
        default: break
        }
        return arguments
    }

    /// The freshly prepared target has exactly one mounted HFS+ partition.
    /// A duplicate label on a different drive never determines the path.
    private func uniqueHFSVolume() throws -> USBTargetIdentity.Volume {
        let target = monitor.target
        let roots = fileManager.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: []) ?? []
        let candidates = roots.compactMap { url -> USBTargetIdentity.Volume? in
            guard url.path.hasPrefix("/Volumes/"), let name = target.mountedBSD(url.path),
                  let id = USBTargetIdentity.entry(name, whole: false),
                  let info = runDiskutilPlistCommand(arguments: ["info", "-plist", "/dev/" + name]),
                  info["ParentWholeDisk"] as? String == target.disk,
                  info["MountPoint"] as? String == url.path,
                  info["FilesystemType"] as? String == "hfs" else { return nil }
            return .init(bsd: name, id: id, path: url.path)
        }
        guard candidates.count == 1, let volume = candidates.first else {
            monitor.invalidate(.identity)
            throw HelperExecutionError.cancelled
        }
        return volume
    }
}
