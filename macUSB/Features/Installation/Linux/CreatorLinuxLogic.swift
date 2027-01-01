import Foundation

extension UniversalInstallationView {
    var isLinuxWorkflow: Bool {
        linuxFlowContext != nil
    }

    var linuxMountPointURLForCleanup: URL? {
        linuxFlowContext?.mountPointURLForCleanup
    }

    var effectiveMountPointForCreation: URL {
        if let linuxMountPointURLForCleanup {
            return linuxMountPointURLForCleanup
        }

        if isWindowsWorkflow {
            return FileManager.default.temporaryDirectory.appendingPathComponent("macUSB_windows_no_mount")
        }

        if isLinuxWorkflow {
            return FileManager.default.temporaryDirectory.appendingPathComponent("macUSB_linux_no_mount")
        }

        return sourceAppURL.deletingLastPathComponent()
    }

    var shouldDetachMountPointAfterFinish: Bool {
        if isWindowsWorkflow {
            return false
        }

        if isLinuxWorkflow {
            return linuxMountPointURLForCleanup != nil
        }
        return true
    }
}
