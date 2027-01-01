import Foundation

/// All access runs on the shared service queue. Persist only the latest USB
/// execution under a root-owned parent. An unfinished record after a daemon
/// restart is ambiguous, so it blocks another write.
enum HelperTargetRegistry {
    static let queue = DispatchQueue(label: "macUSB.helper.service")
    static var otherWork = false
    #if DEBUG
    private static let environment = "debug"
    #else
    private static let environment = "release"
    #endif
    private static let record = URL(fileURLWithPath: "/private/var/db/macUSB-\(environment).json")
    private static var current: HelperTargetStatus? = {
        do {
            let data = try Data(contentsOf: record)
            let saved = try HelperXPCCodec.decode(HelperTargetStatus.self, from: data)
            if saved.phase == .finished, saved.result?.workflowID == saved.id { return saved }
            return .init(id: saved.id, phase: .unknown, result: nil)
        } catch CocoaError.fileReadNoSuchFile { return nil }
        catch { return .init(id: "", phase: .unknown, result: nil) }
    }()

    static var busy: Bool { otherWork || current?.phase == .running || current?.phase == .starting || current?.phase == .stopping }

    static func acceptsWorkDirectory(_ value: HelperTargetRequest) -> Bool {
        let request = value.request
        let work = URL(fileURLWithPath: request.tempWorkPath, isDirectory: true)
        // Foundation can shorten /private/var to /var. Resolve the existing
        // directory with Darwin so the physical root check uses a single form.
        guard work.lastPathComponent == value.target.attempt.uuidString,
              work.deletingLastPathComponent().lastPathComponent == "macUSB_temp",
              let resolved = realpath(work.path, nil) else { return false }
        defer { free(resolved) }
        let canonical = String(cString: resolved)
        var status = stat()
        return canonical.hasPrefix("/private/var/folders/")
            && canonical.hasSuffix("/macUSB_temp/" + value.target.attempt.uuidString)
            && lstat(work.path, &status) == 0 && (status.st_mode & S_IFMT) == S_IFDIR
            && Int(status.st_uid) == request.requesterUID
    }

    static func accepts(_ value: HelperTargetRequest) -> Bool {
        let request = value.request
        guard request.targetBSDName == value.target.disk else { return false }
        switch request.workflowKind {
        case .ppc, .linux, .windows:
            return value.target.volume == nil && !request.needsPreformat
        default:
            if let volume = value.target.volume {
                return !request.needsPreformat && volume.path == request.targetVolumePath
            }
            return request.needsPreformat && request.targetLabel == "mac_USB"
        }
    }

    static func status(_ id: String) -> HelperTargetStatus {
        guard let current, current.id == id else { return .init(id: id, phase: .unknown, result: nil) }
        return current
    }

    private static func save(_ status: HelperTargetStatus) throws {
        // Do not store tool output, account data or source paths.
        var result = status.result
        result?.errorMessage = nil
        let minimal = HelperTargetStatus(id: status.id, phase: status.phase, result: result)
        try HelperXPCCodec.encode(minimal).write(to: record, options: .atomic)
    }

    static func begin(_ id: String) -> Bool {
        guard !busy, current?.phase != .unknown, current?.id != id else { return false }
        let status = HelperTargetStatus(id: id, phase: .starting, result: nil)
        do { try save(status) }
        catch {
            HelperDiagnosticLogging.error("Unable to persist USB start: \(error)", stage: .usb)
            return false
        }
        current = status
        return true
    }

    static func running(_ id: String) { current = .init(id: id, phase: .running, result: nil) }
    static func stopping(_ id: String) {
        if current?.id == id && busy { current = .init(id: id, phase: .stopping, result: nil) }
    }

    static func finish(_ result: HelperWorkflowResultPayload) {
        let status = HelperTargetStatus(id: result.workflowID, phase: .finished, result: result)
        current = status
        do { try save(status) }
        catch { HelperDiagnosticLogging.error("Unable to persist terminal USB status: \(error)", stage: .usb) }
    }
}
