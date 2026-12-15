import Foundation

enum PrivilegedHelperServiceCapabilities {
    static let windowsMacUSBoot = "windows.macusboot.v1"

    static func validatedCapabilities() -> [String] {
        var values = [HelperTargetRequest.capability]
        if (try? HelperWorkflowWindowsMacUSBootArtifactLoader.load()) != nil { values.append(windowsMacUSBoot) }
        return values
    }
}
