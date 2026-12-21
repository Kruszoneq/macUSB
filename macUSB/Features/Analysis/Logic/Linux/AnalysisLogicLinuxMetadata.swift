import Foundation

private enum LinuxMetadataSource {
    case mounted(path: String)
    case archive(url: URL, index: LinuxArchiveIndex)
}

struct LinuxArchiveIndex {
    let topLevelEntries: Set<String>
    let releaseCandidates: [String]
    let hasLiveBootLayout: Bool
    let openMediaVaultInstaller: LinuxInstallerPackageMarker?
}

struct LinuxInstallerPackageMarker {
    let version: String?
}

enum LinuxOpenMediaVaultInstaller {
    // Debian pool path of the openmediavault installer udeb: pool[-udeb]/main/o/openmediavault/<file>.
    static let poolRoots = ["pool-udeb", "pool"]
    static let packageDirectoryComponents = ["main", "o", "openmediavault"]
    private static let installerPrefix = "openmediavault-installer_"

    static func isPackageEntry(_ components: [String]) -> Bool {
        components.count == 5
            && poolRoots.contains(components[0])
            && Array(components[1...3]) == packageDirectoryComponents
    }

    // Any package in the openmediavault pool directory marks the image. The version is the highest
    // installer upstream version (Debian revision dropped), compared numerically; it stays unresolved
    // when no installer package is present or any installer version is not purely numeric.
    static func marker(fromPackageFileNames fileNames: [String]) -> LinuxInstallerPackageMarker? {
        guard !fileNames.isEmpty else { return nil }

        let installerVersions = fileNames
            .filter { $0.hasPrefix(installerPrefix) }
            .map { name -> (text: String, components: [Int]?) in
                let upstream = String(name.dropFirst(installerPrefix.count).prefix { $0 != "-" && $0 != "_" })
                return (upstream, numericComponents(upstream))
            }

        guard !installerVersions.isEmpty,
              installerVersions.allSatisfy({ $0.components != nil }) else {
            return LinuxInstallerPackageMarker(version: nil)
        }

        let highest = installerVersions.max { lhs, rhs in
            isNumericVersion(lhs.components ?? [], lowerThan: rhs.components ?? [])
        }
        return LinuxInstallerPackageMarker(version: highest?.text)
    }

    private static func numericComponents(_ version: String) -> [Int]? {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        guard !parts.isEmpty else { return nil }
        var components: [Int] = []
        for part in parts {
            guard !part.isEmpty, part.allSatisfy(\.isASCII), let value = Int(part) else { return nil }
            components.append(value)
        }
        return components
    }

    private static func isNumericVersion(_ lhs: [Int], lowerThan rhs: [Int]) -> Bool {
        for index in 0..<max(lhs.count, rhs.count) {
            let left = index < lhs.count ? lhs[index] : 0
            let right = index < rhs.count ? rhs[index] : 0
            if left != right { return left < right }
        }
        return false
    }
}

enum LinuxLiveBootLayout {
    // Debian live-boot layout: `live/filesystem.squashfs` plus a `vmlinuz*` kernel in `live/` or at the root.
    static let squashfsComponents = ["live", "filesystem.squashfs"]

    static func isKernelEntry(_ components: [String]) -> Bool {
        switch components.count {
        case 1:
            return components[0].hasPrefix("vmlinuz")
        case 2:
            return components[0] == "live" && components[1].hasPrefix("vmlinuz")
        default:
            return false
        }
    }
}

enum LinuxBootConfigLine {
    // Kernel load commands at line start, tolerating any whitespace: `linux`, `linuxefi`, `linux16`,
    // or a GRUB variable such as `$linux_cmd`, followed by an absolute kernel path.
    private static let kernelLoadRegex = try? NSRegularExpression(
        pattern: #"^\s*(linux(?:efi|16)?|\$\{?[a-z_]*linux[a-z_]*\}?)\s+/"#,
        options: [.caseInsensitive]
    )

    static func loadsKernel(_ line: String) -> Bool {
        guard let kernelLoadRegex else { return false }
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        return kernelLoadRegex.firstMatch(in: line, options: [], range: range) != nil
    }

    static func isComment(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("#")
    }
}

struct LinuxImageMetadata {
    let sourcePath: String
    let sourceURL: URL
    let volumeName: String
    let topLevelEntries: Set<String>
    let diskInfo: String?
    let treeInfo: [String: [String: String]]
    let distroReleaseFields: [String: String]
    let archVersion: String?
    let versionTxt: String?
    let readmeHints: String
    let grubHints: String
    let hasBootConfigWithLinuxKernel: Bool
    let hasLiveBootLayout: Bool
    let openMediaVaultInstaller: LinuxInstallerPackageMarker?
    let misoLabel: String?
    let evidence: [String]
}

extension AnalysisLogic {
    func readLinuxMetadata(fromMountPath mountPath: String, sourceURL: URL) -> LinuxImageMetadata {
        readLinuxMetadata(source: .mounted(path: mountPath), sourceURL: sourceURL)
    }

    func readLinuxMetadataFromArchive(sourceURL: URL) -> LinuxImageMetadata? {
        guard let archiveIndex = indexLinuxArchive(sourceURL: sourceURL),
              !archiveIndex.topLevelEntries.isEmpty else {
            self.logLinux("bsdtar fallback: failed to read archive file list: \(sourceURL.lastPathComponent)")
            return nil
        }

        return readLinuxMetadata(source: .archive(url: sourceURL, index: archiveIndex), sourceURL: sourceURL)
    }

    private func readLinuxMetadata(source: LinuxMetadataSource, sourceURL: URL) -> LinuxImageMetadata {
        let sourcePath: String
        let volumeName: String
        let topLevelEntries: Set<String>
        let textReader: (_ relativePath: String, _ maxBytes: Int) -> String?

        switch source {
        case .mounted(let mountPath):
            sourcePath = mountPath
            volumeName = URL(fileURLWithPath: mountPath).lastPathComponent
            if let entries = try? FileManager.default.contentsOfDirectory(atPath: mountPath) {
                topLevelEntries = Set(entries)
            } else {
                topLevelEntries = []
            }
            textReader = { [weak self] relativePath, maxBytes in
                self?.readLinuxTextFile(fromMountPath: mountPath, relativePath: relativePath, maxBytes: maxBytes)
            }
        case .archive(let archiveURL, let archiveIndex):
            sourcePath = archiveURL.path
            volumeName = archiveURL.lastPathComponent
            topLevelEntries = archiveIndex.topLevelEntries
            textReader = { [weak self] relativePath, maxBytes in
                self?.readLinuxArchiveTextFile(sourceURL: archiveURL, relativePath: relativePath, maxBytes: maxBytes)
            }
        }

        var evidence: [String] = []

        let diskInfo = textReader(".disk/info", 64_000)?.singleLineCollapsed
        if diskInfo != nil {
            evidence.append(".disk/info")
        }

        var treeInfoSections: [String: [String: String]] = [:]
        var treeInfoPath: String?
        for candidate in [".treeinfo", "install/.treeinfo"] {
            if let content = textReader(candidate, 64_000) {
                treeInfoSections = parseLinuxINISections(content)
                treeInfoPath = candidate
                break
            }
        }
        if let treeInfoPath {
            evidence.append(treeInfoPath)
        }

        let distroRelease: (path: String?, fields: [String: String])
        switch source {
        case .mounted(let mountPath):
            distroRelease = readLinuxDistroReleaseFields(fromMountPath: mountPath)
        case .archive(_, let archiveIndex):
            distroRelease = readLinuxDistroReleaseFields(fromArchiveReleaseCandidates: archiveIndex.releaseCandidates, textReader: textReader)
        }
        if let releasePath = distroRelease.path {
            evidence.append(releasePath)
        }

        let archVersion = textReader("arch/version", 64_000)?.singleLineCollapsed
        if archVersion != nil {
            evidence.append("arch/version")
        }

        let versionTxt = textReader("version.txt", 64_000)?.singleLineCollapsed
        if versionTxt != nil {
            evidence.append("version.txt")
        }

        let readmeHints = readLinuxReadmeHints(textReader: textReader)
        if !readmeHints.isEmpty {
            evidence.append("README.txt")
        }

        let grubHints = readLinuxGrubHints(textReader: textReader)
        if !grubHints.isEmpty {
            evidence.append("boot-config")
        }
        let hasBootConfigWithLinuxKernel = linuxBootConfigContainsKernelMenu(grubHints)
        if hasBootConfigWithLinuxKernel {
            evidence.append("boot-menu-linux-kernel")
        }

        let hasLiveBootLayout: Bool
        switch source {
        case .mounted(let mountPath):
            hasLiveBootLayout = linuxMountedImageHasLiveBootLayout(mountPath: mountPath, topLevelEntries: topLevelEntries)
        case .archive(_, let archiveIndex):
            hasLiveBootLayout = archiveIndex.hasLiveBootLayout
        }
        if hasLiveBootLayout {
            evidence.append("live-boot-layout")
        }

        let openMediaVaultInstaller: LinuxInstallerPackageMarker?
        switch source {
        case .mounted(let mountPath):
            openMediaVaultInstaller = linuxMountedOpenMediaVaultInstaller(mountPath: mountPath)
        case .archive(_, let archiveIndex):
            openMediaVaultInstaller = archiveIndex.openMediaVaultInstaller
        }
        if openMediaVaultInstaller != nil {
            evidence.append("openmediavault-pool-package")
        }

        let misoLabel = extractFirstRegexMatch(
            pattern: #"misolabel=([A-Za-z0-9_\-\.]+)"#,
            in: grubHints,
            captureGroup: 1
        )
        if misoLabel != nil {
            evidence.append("misolabel")
        }

        return LinuxImageMetadata(
            sourcePath: sourcePath,
            sourceURL: sourceURL,
            volumeName: volumeName,
            topLevelEntries: topLevelEntries,
            diskInfo: diskInfo,
            treeInfo: treeInfoSections,
            distroReleaseFields: distroRelease.fields,
            archVersion: archVersion,
            versionTxt: versionTxt,
            readmeHints: readmeHints,
            grubHints: grubHints,
            hasBootConfigWithLinuxKernel: hasBootConfigWithLinuxKernel,
            hasLiveBootLayout: hasLiveBootLayout,
            openMediaVaultInstaller: openMediaVaultInstaller,
            misoLabel: misoLabel,
            evidence: evidence
        )
    }

    private func readLinuxDistroReleaseFields(fromMountPath mountPath: String) -> (path: String?, fields: [String: String]) {
        let distsURL = URL(fileURLWithPath: mountPath).appendingPathComponent("dists", isDirectory: true)
        let fm = FileManager.default

        guard fm.fileExists(atPath: distsURL.path),
              let entries = try? fm.contentsOfDirectory(at: distsURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return (nil, [:])
        }

        let directories = entries
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        for directory in directories {
            let releaseURL = directory.appendingPathComponent("Release", isDirectory: false)
            guard let content = readLinuxTextFile(atAbsolutePath: releaseURL.path) else { continue }
            let fields = parseLinuxReleaseFields(content)
            if !fields.isEmpty {
                return ("dists/\(directory.lastPathComponent)/Release", fields)
            }
        }

        return (nil, [:])
    }

    private func readLinuxDistroReleaseFields(
        fromArchiveReleaseCandidates releaseCandidates: [String],
        textReader: (_ relativePath: String, _ maxBytes: Int) -> String?
    ) -> (path: String?, fields: [String: String]) {
        for candidate in releaseCandidates {
            guard let content = textReader(candidate, 64_000) else { continue }
            let fields = parseLinuxReleaseFields(content)
            if !fields.isEmpty {
                return (candidate, fields)
            }
        }

        return (nil, [:])
    }

    private func parseLinuxReleaseFields(_ content: String) -> [String: String] {
        var fields: [String: String] = [:]
        let allowedKeys = Set(["Origin", "Label", "Suite", "Version", "Codename", "Description", "Architectures"])

        for line in content.split(whereSeparator: \.isNewline) {
            guard let separatorIndex = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<separatorIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard allowedKeys.contains(key) else { continue }
            let valueStart = line.index(after: separatorIndex)
            let value = String(line[valueStart...]).trimmingCharacters(in: .whitespacesAndNewlines)
            fields[key] = value
        }

        return fields
    }

    private func parseLinuxINISections(_ content: String) -> [String: [String: String]] {
        var result: [String: [String: String]] = [:]
        var currentSection = ""

        for rawLine in content.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") || line.hasPrefix(";") {
                continue
            }
            if line.hasPrefix("[") && line.hasSuffix("]") {
                currentSection = String(line.dropFirst().dropLast()).lowercased()
                continue
            }
            guard let separatorIndex = line.firstIndex(of: "=") else { continue }
            let key = String(line[..<separatorIndex]).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let valueStart = line.index(after: separatorIndex)
            let value = String(line[valueStart...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if result[currentSection] == nil {
                result[currentSection] = [:]
            }
            result[currentSection]?[key] = value
        }

        return result
    }

    private func readLinuxGrubHints(textReader: (_ relativePath: String, _ maxBytes: Int) -> String?) -> String {
        let candidates = [
            "boot/grub/grub.cfg",
            "boot/grub/loopback.cfg",
            "boot/grub2/grub.cfg",
            "EFI/BOOT/grub.cfg",
            "boot/grub/kernels.cfg",
            "boot/syslinux/syslinux.cfg",
            "boot/x86_64/loader/isolinux.cfg"
        ]

        let keywordList = [
            "menuentry",
            "gnu-linux",
            "rd.live.image",
            "rd.live.dir=",
            "boot=casper",
            "boot=live",
            "arch linux",
            "manjaro",
            "ubuntu",
            "xubuntu",
            "linux mint",
            "debian",
            "kali",
            "fedora",
            "almalinux",
            "opensuse",
            "pop_os",
            "pop-os",
            "nixos",
            "garuda",
            "gentoo",
            "misolabel",
            "archisobasedir",
            "misobasedir=",
            "root=miso:",
            "linux /",
            "linux\t",
            "linux16 "
        ]

        var snippets: [String] = []
        for candidate in candidates {
            guard let text = textReader(candidate, 160_000) else {
                continue
            }
            let lines = text
                .split(whereSeparator: \.isNewline)
                .map(String.init)
                .filter { line in
                    guard !LinuxBootConfigLine.isComment(line) else { return false }
                    let lower = line.lowercased()
                    return keywordList.contains { lower.contains($0) } || LinuxBootConfigLine.loadsKernel(line)
                }
                .prefix(120)
            if !lines.isEmpty {
                snippets.append(lines.joined(separator: "\n"))
            }
        }

        return snippets.joined(separator: "\n")
    }

    private func linuxMountedImageHasLiveBootLayout(mountPath: String, topLevelEntries: Set<String>) -> Bool {
        let fm = FileManager.default
        let rootURL = URL(fileURLWithPath: mountPath, isDirectory: true)
        let squashfsPath = LinuxLiveBootLayout.squashfsComponents
            .reduce(rootURL) { $0.appendingPathComponent($1) }
            .path
        guard fm.fileExists(atPath: squashfsPath) else { return false }

        if topLevelEntries.contains(where: { LinuxLiveBootLayout.isKernelEntry([$0]) }) {
            return true
        }

        let liveEntries = (try? fm.contentsOfDirectory(atPath: rootURL.appendingPathComponent("live", isDirectory: true).path)) ?? []
        return liveEntries.contains { LinuxLiveBootLayout.isKernelEntry(["live", $0]) }
    }

    private func linuxMountedOpenMediaVaultInstaller(mountPath: String) -> LinuxInstallerPackageMarker? {
        let rootURL = URL(fileURLWithPath: mountPath, isDirectory: true)
        var fileNames: [String] = []
        for poolRoot in LinuxOpenMediaVaultInstaller.poolRoots {
            let directoryPath = ([poolRoot] + LinuxOpenMediaVaultInstaller.packageDirectoryComponents)
                .reduce(rootURL) { $0.appendingPathComponent($1, isDirectory: true) }
                .path
            if let entries = try? FileManager.default.contentsOfDirectory(atPath: directoryPath) {
                fileNames.append(contentsOf: entries)
            }
        }
        return LinuxOpenMediaVaultInstaller.marker(fromPackageFileNames: fileNames)
    }

    private func linuxBootConfigContainsKernelMenu(_ grubHints: String) -> Bool {
        let hasMenuentry = grubHints.lowercased().contains("menuentry")
        let hasKernelLine = grubHints
            .split(whereSeparator: \.isNewline)
            .contains { LinuxBootConfigLine.loadsKernel(String($0)) }
        return hasMenuentry && hasKernelLine
    }

    private func readLinuxReadmeHints(textReader: (_ relativePath: String, _ maxBytes: Int) -> String?) -> String {
        guard let readme = textReader("README.txt", 64_000) else {
            return ""
        }
        let keywords = ["gentoo", "linux", "livecd", "boot", "kernel"]
        let lines = readme
            .split(whereSeparator: \.isNewline)
            .map(String.init)
            .filter { line in
                let lower = line.lowercased()
                return keywords.contains { lower.contains($0) }
            }
            .prefix(80)
        return lines.joined(separator: "\n")
    }

    private func readLinuxTextFile(fromMountPath mountPath: String, relativePath: String, maxBytes: Int = 64_000) -> String? {
        let absolutePath = URL(fileURLWithPath: mountPath)
            .appendingPathComponent(relativePath, isDirectory: false)
            .path
        return readLinuxTextFile(atAbsolutePath: absolutePath, maxBytes: maxBytes)
    }

    private func readLinuxTextFile(atAbsolutePath path: String, maxBytes: Int = 64_000) -> String? {
        guard FileManager.default.fileExists(atPath: path),
              let fileHandle = FileHandle(forReadingAtPath: path) else {
            return nil
        }

        defer {
            try? fileHandle.close()
        }

        let data = fileHandle.readData(ofLength: maxBytes)
        guard !data.isEmpty else { return nil }
        return String(decoding: data, as: UTF8.self)
    }
}

private extension String {
    var singleLineCollapsed: String {
        self
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
