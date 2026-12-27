import Foundation

/// Keeps file system locations out of diagnostic logs.
///
/// Log messages name a file, folder, or volume only by its last path component. Items in a
/// temporary location carry `temporaryLocationMarker` in place of their folder. Device nodes
/// such as `/dev/disk4` are identifiers, not locations, and stay unchanged. The app and the
/// helper share this file, and the contract is in `docs/reference/platform/LOGGING_CONTRACT.md`.
nonisolated enum DiagnosticPath {
    static let temporaryLocationMarker = "[temporary_location]"

    /// Name to log for a known path. Use it in every authored message that identifies a file.
    static func name(_ path: String?) -> String {
        guard let path, !path.isEmpty else { return "none" }
        guard path.hasPrefix("/"), path != "/dev", !path.hasPrefix("/dev/") else { return path }

        let components = path.split(separator: "/").map(String.init)
        guard let last = components.last else { return path }
        guard let depth = temporaryRootDepth(of: components) else { return last }
        return components.count > depth ? "\(temporaryLocationMarker)/\(last)" : temporaryLocationMarker
    }

    static func name(_ url: URL?) -> String {
        name(url?.path)
    }

    /// Command arguments with every path, including the value of `key=/path`, reduced to its name.
    static func arguments(_ arguments: [String]) -> String {
        arguments.map { argument in
            if isLocalPath(argument) { return name(argument) }
            guard let separator = argument.firstIndex(of: "=") else { return argument }
            let value = String(argument[argument.index(after: separator)...])
            return isLocalPath(value) ? "\(argument[...separator])\(name(value))" : argument
        }
        .joined(separator: " ")
    }

    /// Replaces the paths embedded in text that macUSB did not compose, such as tool output and
    /// system error descriptions. Both loggers apply it to every message.
    static func redact(_ message: String) -> String {
        guard message.contains("/") else { return message }
        return patterns.reduce(message) { text, pattern in
            let result = NSMutableString(string: text)
            let matches = pattern.matches(in: text, range: NSRange(location: 0, length: result.length))
            for match in matches.reversed() {
                result.replaceCharacters(in: match.range, with: nameOfMatch(result.substring(with: match.range)))
            }
            return result as String
        }
    }
}

nonisolated private extension DiagnosticPath {
    /// Top-level folders of macOS. Limiting matches to them leaves web addresses, ratios, and
    /// paths inside an installer image or application untouched.
    static let roots = "Users|Volumes|Applications|Library|System|Network|private|var|tmp|usr|bin|sbin|opt|etc|cores|home"

    static let patterns: [NSRegularExpression] = {
        let start = #"(?:file://(?:localhost)?)?/(?:\#(roots))(?![\w-]|\.\w)"#
        // Quotation marks delimit a path exactly, including its spaces.
        let quoted = [("\"", "\""), ("“„”", "“”"), ("«", "»"), ("‘", "’"), ("'", "'"), ("`", "`")].map { open, close in
            #"(?<=[\#(open)])\#(start)[^\#(close)\n]*(?=[\#(close)])"#
        }
        // Without quotation marks, a space belongs to the path only when a later word continues
        // it with a slash. The words after the last slash already are the end of the name.
        // Possessive quantifiers keep long lines within the matching limits of the regex engine.
        let character = #"(?:[^\s/"“”„«»<>|;:,()\[\]{}='’‘`\\]++|\\.|,(?=[^\s/])|['’](?=\p{L})|\([^()\s/]*+\))"#
        let rest = "(?:\(character)|/)*+"
        let continuation = "(?: (?!-)(?:\(character)++ (?!-)){0,6}\(character)++/\(rest))*"
        let unquoted = #"(?<![^\s=:,;(\[{<>|"'“„‘«`])\#(start)\#(rest)\#(continuation)"#
        return (quoted + [unquoted]).compactMap { try? NSRegularExpression(pattern: $0) }
    }()

    static let rootNames = Set(roots.split(separator: "|").map(String.init))

    static func isLocalPath(_ value: String) -> Bool {
        guard value.hasPrefix("/"), let first = value.split(separator: "/").first else { return false }
        return rootNames.contains(String(first))
    }

    static func nameOfMatch(_ match: String) -> String {
        guard match.hasPrefix("file://"), let slash = match.dropFirst(7).firstIndex(of: "/") else { return name(match) }
        let path = String(match[slash...])
        return name(path.removingPercentEncoding ?? path)
    }

    /// Number of leading components that form the temporary folder itself, or `nil` when the
    /// path is not in a temporary location.
    static func temporaryRootDepth(of components: [String]) -> Int? {
        let offset = components.first == "private" ? 1 : 0
        let path = Array(components.dropFirst(offset))
        if path.first == "tmp" { return offset + 1 }
        if path.starts(with: ["var", "tmp"]) { return offset + 2 }
        // /var/folders/<two characters>/<user hash>/<T, C, or 0>
        if path.starts(with: ["var", "folders"]) { return offset + 5 }

        let current = NSTemporaryDirectory().split(separator: "/").map(String.init)
        return !current.isEmpty && components.starts(with: current) ? current.count : nil
    }
}
