import Foundation

enum MacOSDiskImageNamingPolicy {
    static func baseName(for entry: MacOSInstallerEntry) -> String {
        let family = sanitizedComponent(entry.family)
        let version = sanitizedComponent(entry.version)
        let betaSuffix = entry.releaseChannel == .publicBeta ? " Beta" : ""
        return "\(family) \(version)\(betaSuffix)"
    }

    static func preferredFileName(for entry: MacOSInstallerEntry) -> String {
        "\(baseName(for: entry)).dmg"
    }

    private static func sanitizedComponent(_ value: String) -> String {
        let invalidCharacters = CharacterSet(charactersIn: "/:")
            .union(.controlCharacters)
        let components = value.components(separatedBy: invalidCharacters)
        let sanitized = components
            .filter { !$0.isEmpty }
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return sanitized.isEmpty ? "macOS" : sanitized
    }
}
