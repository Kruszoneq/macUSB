import Foundation
import IOKit
import IOKit.storage

nonisolated struct USBTargetIdentity: Codable, Equatable, Sendable {
    struct Volume: Codable, Equatable, Sendable {
        let bsd: String
        let id: UInt64
        let path: String
    }

    let attempt: UUID
    let disk: String
    let id: UInt64
    let volume: Volume?

    static func entry(_ name: String, whole: Bool) -> UInt64? {
        guard let match = IOBSDNameMatching(0, 0, name) else { return nil }
        let service = IOServiceGetMatchingService(0, match)
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var id: UInt64 = 0
        guard IOObjectConformsTo(service, "IOMedia") != 0,
              IORegistryEntryCreateCFProperty(service, kIOMediaWholeKey as CFString, nil, 0)?.takeRetainedValue() as? Bool == whole,
              IORegistryEntryGetRegistryEntryID(service, &id) == KERN_SUCCESS, id != 0 else { return nil }
        return id
    }

    var connected: Bool {
        disk.range(of: #"^disk[0-9]+\z"#, options: .regularExpression) != nil &&
        Self.entry(disk, whole: true) == id
    }

    func owns(_ bsd: String) -> Bool {
        guard connected, bsd.hasPrefix(disk + "s"),
              UInt32(bsd.dropFirst(disk.count + 1)) != nil,
              let match = IOBSDNameMatching(0, 0, bsd) else { return false }
        var child = IOServiceGetMatchingService(0, match)
        guard child != 0 else { return false }
        defer { IOObjectRelease(child) }
        while true {
            var parent: io_registry_entry_t = 0
            guard IORegistryEntryGetParentEntry(child, kIOServicePlane, &parent) == KERN_SUCCESS else { return false }
            IOObjectRelease(child)
            child = parent
            if IORegistryEntryCreateCFProperty(child, kIOMediaWholeKey as CFString, nil, 0)?.takeRetainedValue() as? Bool == true {
                var current: UInt64 = 0
                return IORegistryEntryGetRegistryEntryID(child, &current) == KERN_SUCCESS && current == id
            }
        }
    }

    func mountedBSD(_ path: String, descriptor: Int32? = nil) -> String? {
        var info = statfs()
        guard (descriptor.map { fstatfs($0, &info) } ?? statfs(path, &info)) == 0 else { return nil }
        func string<T>(_ bytes: inout T) -> String {
            withUnsafeBytes(of: &bytes) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        }
        let source = string(&info.f_mntfromname)
        guard string(&info.f_mntonname) == path, source.hasPrefix("/dev/") else { return nil }
        let name = String(source.dropFirst(5))
        guard owns(name), volume == nil || name == volume?.bsd else { return nil }
        return name
    }

    var originalScope: Bool {
        guard let volume else { return connected }
        return mountedBSD(volume.path) == volume.bsd && Self.entry(volume.bsd, whole: false) == volume.id && connected
    }
}

nonisolated enum USBTargetLoss: String, Codable, Error, Sendable {
    case disconnected, identity, transport
}

/// The callback owns no Swift pointer. A unique cookie is removed on teardown
/// so even notifications already queued cannot address a later attempt.
nonisolated final class USBTargetMonitor: @unchecked Sendable {
    private static let events = DispatchQueue(label: "macUSB.media.termination", qos: .userInitiated)
    private static let registry = NSLock()
    private static var next = 0
    private static var callbacks: [Int: (UInt64?) -> Void] = [:]
    private let cookie: Int
    let target: USBTargetIdentity
    private let lock = NSLock()
    private var port: IONotificationPortRef?
    private var iterator: io_iterator_t = 0
    private var failure: USBTargetLoss?
    private var helperEvidence: (String, Bool)?
    var evidence: (String, Bool)? { lock.withLock { helperEvidence } }
    private var handler: ((USBTargetLoss) -> Void)?
    private var closed = false

    init(_ target: USBTargetIdentity) {
        self.target = target
        cookie = Self.registry.withLock { Self.next += 1; return Self.next }
    }

    var loss: USBTargetLoss? { lock.withLock { failure } }

    /// For short, nonblocking submissions only. A termination already recorded
    /// on the event queue must prevent dispatch even after a successful probe.
    func submit(_ action: () throws -> Void) rethrows -> Bool {
        try lock.withLock {
            guard !closed, failure == nil else { return false }
            try action()
            return true
        }
    }

    var isClosed: Bool { lock.withLock { closed } }

    func observe(_ action: @escaping (USBTargetLoss) -> Void) {
        let prior = lock.withLock { handler = action; return failure }
        if let prior { action(prior) }
    }

    func invalidate(_ cause: USBTargetLoss, evidence: (String, Bool)? = nil) {
        let action = lock.withLock { () -> ((USBTargetLoss) -> Void)? in
            guard !closed else { return nil }
            if helperEvidence == nil { helperEvidence = evidence }
            guard failure == nil || (cause == .disconnected && failure == .transport) else { return nil }
            failure = cause
            return handler
        }
        action?(cause)
    }

    @discardableResult
    func check(original: Bool = false) -> Bool {
        guard lock.withLock({ !closed && failure == nil }) else { return false }
        if !target.connected { invalidate(.identity) }
        else if original && !target.originalScope { invalidate(.identity) }
        return lock.withLock { !closed && failure == nil }
    }

    func start() -> Bool {
        guard check(original: true), let p = IONotificationPortCreate(0) else {
            invalidate(.identity)
            return false
        }
        port = p
        Self.registry.withLock {
            Self.callbacks[cookie] = { [weak self] terminated in
                guard let self else { return }
                if terminated == self.target.id { self.invalidate(.disconnected) }
                else if terminated == nil { self.invalidate(.identity) }
            }
        }
        IONotificationPortSetDispatchQueue(p, Self.events)
        guard let match = IORegistryEntryIDMatching(target.id),
              IOServiceAddMatchingNotification(p, kIOTerminatedNotification, match, { context, iterator in
                  guard let context else { return }
                  USBTargetMonitor.drain(iterator, cookie: Int(bitPattern: context))
              }, UnsafeMutableRawPointer(bitPattern: cookie), &iterator) == KERN_SUCCESS else {
            invalidate(.identity)
            return false
        }
        Self.events.sync { Self.drain(iterator, cookie: cookie) }
        return check(original: true)
    }

    private static func drain(_ iterator: io_iterator_t, cookie: Int) {
        while case let item = IOIteratorNext(iterator), item != 0 {
            var entry: UInt64 = 0
            let known = IORegistryEntryGetRegistryEntryID(item, &entry) == KERN_SUCCESS
            IOObjectRelease(item)
            let callback = registry.withLock { callbacks[cookie] }
            callback?(known ? entry : nil)
        }
    }

    func close() {
        guard lock.withLock({ if closed { return false }; closed = true; handler = nil; return true }) else { return }
        _ = Self.registry.withLock { Self.callbacks.removeValue(forKey: cookie) }
        if let port { IONotificationPortDestroy(port) }
        let token = iterator
        if token != 0 { Self.events.async { IOObjectRelease(token) } }
    }

    deinit { close() }
}
