import Foundation
import Darwin

final class PrivilegedHelperService: NSObject, PrivilegedHelperToolXPCProtocol {
    weak var connection: NSXPCConnection?

    private var activeWorkflowID: String?
    private var activeExecutor: HelperWorkflowExecutor?
    private var activeDownloaderAssemblyID: String?
    private var activeDownloaderAssemblyExecutor: DownloaderAssemblyExecutor?
    private var isRosettaInstallationActive = false
    private var workflowLifecycleLease: HelperProcessLifecycle.Lease?
    private var downloaderAssemblyLifecycleLease: HelperProcessLifecycle.Lease?
    private var rosettaLifecycleLease: HelperProcessLifecycle.Lease?
    private let queue = HelperTargetRegistry.queue
    private var disconnected = false

    func targetStatus(_ id: String, reply: @escaping (NSData?) -> Void) {
        queue.async {
            let status = HelperTargetRegistry.status(id)
            reply((try? HelperXPCCodec.encode(status)) as NSData?)
        }
    }

    func invalidateTarget(_ id: String, reason: String) {
        queue.async {
            guard self.activeWorkflowID == id else { return }
            self.activeExecutor?.monitor.invalidate(reason == USBTargetLoss.disconnected.rawValue ? .disconnected : .identity)
        }
    }

    func startMonitoredWorkflow(_ requestData: NSData, reply: @escaping (NSString?, NSError?) -> Void) {
        queue.async { [self] in
            guard !self.disconnected, !HelperTargetRegistry.busy, self.activeExecutor == nil,
                  self.activeDownloaderAssemblyExecutor == nil,
                  !self.isRosettaInstallationActive else {
                let error = NSError(
                    domain: "macUSBHelper",
                    code: 409,
                    userInfo: [NSLocalizedDescriptionKey: "Helper realizuje już inne zadanie."]
                )
                reply(nil, error)
                return
            }

            let envelope: HelperTargetRequest
            let request: HelperWorkflowRequestPayload
            do {
                envelope = try HelperXPCCodec.decode(HelperTargetRequest.self, from: requestData as Data)
                request = envelope.request
            } catch {
                let err = NSError(
                    domain: "macUSBHelper",
                    code: 400,
                    userInfo: [NSLocalizedDescriptionKey: "Nieprawidłowe żądanie helpera: \(error.localizedDescription)"]
                )
                reply(nil, err)
                return
            }

            guard request.workflowKind != .windows || request.windowsBootMode != nil else {
                let error = NSError(
                    domain: "macUSBHelper",
                    code: 422,
                    userInfo: [NSLocalizedDescriptionKey: "Żądanie workflow Windows nie zawiera wymaganego trybu rozruchu."]
                )
                reply(nil, error)
                return
            }

            let workflowID = envelope.id
            // The requester UID decides whose session and work directory the helper uses. Accept it
            // only when it matches the user of the XPC connection, which the system reports.
            let connectionUID = self.connection?.effectiveUserIdentifier
            guard let connectionUID, request.requesterUID == Int(connectionUID) else {
                HelperDiagnosticLogging.error(
                    "USB admission rejected: requester uid \(request.requesterUID.map(String.init) ?? "missing") does not match the XPC connection uid \(connectionUID.map(String.init) ?? "unavailable"), execution=\(workflowID).",
                    stage: .usb
                )
                reply(nil, NSError(domain: "macUSB.target", code: 403))
                return
            }
            guard HelperTargetRegistry.acceptsWorkDirectory(envelope) else {
                HelperDiagnosticLogging.error("USB admission rejected: invalid work directory, execution=\(workflowID).", stage: .usb)
                reply(nil, NSError(domain: "macUSB.target", code: 422))
                return
            }
            do {
                let evidence = try HelperTargetEligibility.validate(envelope.target)
                HelperDiagnosticLogging.info("USB target eligibility confirmed: \(evidence), execution=\(workflowID).", stage: .usb)
            } catch {
                HelperDiagnosticLogging.error("USB admission rejected: target not eligible: \(error), execution=\(workflowID).", stage: .usb)
                reply(nil, NSError(domain: "macUSB.target", code: 406))
                return
            }
            do {
                let evidence = try HelperTargetSourceSeparation.validate(request, target: envelope.target)
                HelperDiagnosticLogging.info("USB source separation confirmed: \(evidence), execution=\(workflowID).", stage: .usb)
            } catch {
                HelperDiagnosticLogging.error("USB admission rejected: \(error), execution=\(workflowID).", stage: .usb)
                reply(nil, NSError(domain: "macUSB.target", code: 423))
                return
            }
            let monitor = USBTargetMonitor(envelope.target)
            guard HelperTargetRegistry.accepts(envelope), monitor.start() else {
                HelperDiagnosticLogging.error("USB admission rejected: target scope or monitor, execution=\(workflowID).", stage: .usb)
                reply(nil, NSError(domain: "macUSB.target", code: 412))
                return
            }
            guard HelperTargetRegistry.begin(workflowID) else {
                reply(nil, NSError(domain: "macUSB.target", code: 409))
                return
            }
            let executor = HelperWorkflowExecutor(
                monitor: monitor,
                request: request,
                workflowID: workflowID,
                sendEvent: { [weak self] event in
                    self?.sendProgress(event)
                }
            )

            monitor.observe { [weak executor, weak self] reason in
                guard let executor else { return }
                executor.interrupt()
                HelperDiagnosticLogging.info("Mandatory interruption: execution=\(workflowID), reason=\(reason.rawValue).", stage: .usb)
                let (stage, modified) = executor.snapshot()
                let client = self?.connection?.remoteObjectProxyWithErrorHandler { _ in } as? PrivilegedHelperClientXPCProtocol
                client?.targetLost(workflowID, reason: reason.rawValue, stage: stage, modified: modified)
                HelperTargetRegistry.queue.async { HelperTargetRegistry.stopping(workflowID) }
            }
            HelperTargetRegistry.running(workflowID)
            self.activeWorkflowID = workflowID
            self.activeExecutor = executor
            self.workflowLifecycleLease = HelperProcessLifecycle.shared.beginOperation()
            reply(workflowID as NSString, nil)

            DispatchQueue.global(qos: .userInitiated).async {
                let result = executor.run()
                self.queue.async {
                    monitor.check()
                    monitor.close()
                    var terminal = result
                    let (stage, modified) = executor.snapshot()
                    terminal.mayHaveWritten = modified
                    terminal.cleanupSucceeded = executor.cleanupSucceeded
                    if let loss = monitor.loss {
                        terminal = HelperWorkflowResultPayload(loss: loss, interruptionStage: stage,
                            mayHaveWritten: modified, cleanupSucceeded: executor.cleanupSucceeded,
                            workflowID: workflowID, success: false, failedStage: stage,
                            errorCode: nil, errorMessage: nil, isUserCancelled: false)
                    }
                    HelperDiagnosticLogging.info("USB execution finished: execution=\(workflowID), stage=\(stage), modified=\(modified), cleanup=\(String(describing: terminal.cleanupSucceeded)).", stage: .usb)
                    HelperTargetRegistry.finish(terminal)
                    self.sendResult(terminal)
                    self.activeWorkflowID = nil
                    self.activeExecutor = nil
                    self.workflowLifecycleLease?.finish()
                    self.workflowLifecycleLease = nil
                }
            }
        }
    }

    func cancelWorkflow(_ workflowID: String, reply: @escaping (Bool, NSError?) -> Void) {
        queue.async {
            guard self.activeWorkflowID == workflowID, let executor = self.activeExecutor else {
                reply(false, nil)
                return
            }
            reply(executor.cancel(), nil)
        }
    }

    func startDownloaderAssembly(_ requestData: NSData, reply: @escaping (NSString?, NSError?) -> Void) {
        queue.async { [self] in
            guard !self.disconnected, !HelperTargetRegistry.busy, self.activeExecutor == nil,
                  self.activeDownloaderAssemblyExecutor == nil,
                  !self.isRosettaInstallationActive else {
                let error = NSError(
                    domain: "macUSBHelper",
                    code: 409,
                    userInfo: [NSLocalizedDescriptionKey: "Helper realizuje już inne zadanie."]
                )
                reply(nil, error)
                return
            }

            let request: DownloaderAssemblyRequestPayload
            do {
                request = try HelperXPCCodec.decode(DownloaderAssemblyRequestPayload.self, from: requestData as Data)
            } catch {
                let err = NSError(
                    domain: "macUSBHelper",
                    code: 400,
                    userInfo: [NSLocalizedDescriptionKey: "Nieprawidłowe żądanie assembly downloadera: \(error.localizedDescription)"]
                )
                reply(nil, err)
                return
            }

            let workflowID = UUID().uuidString
            let executor = DownloaderAssemblyExecutor(
                request: request,
                workflowID: workflowID,
                connectionUID: self.connection?.effectiveUserIdentifier,
                sendProgress: { [weak self] event in
                    self?.sendDownloaderAssemblyProgress(event)
                }
            )

            HelperTargetRegistry.otherWork = true
            self.activeDownloaderAssemblyID = workflowID
            self.activeDownloaderAssemblyExecutor = executor
            self.downloaderAssemblyLifecycleLease = HelperProcessLifecycle.shared.beginOperation()
            reply(workflowID as NSString, nil)

            DispatchQueue.global(qos: .userInitiated).async {
                let result = executor.run()
                self.queue.async {
                    self.sendDownloaderAssemblyResult(result)
                    HelperTargetRegistry.otherWork = false
                    self.activeDownloaderAssemblyID = nil
                    self.activeDownloaderAssemblyExecutor = nil
                    self.downloaderAssemblyLifecycleLease?.finish()
                    self.downloaderAssemblyLifecycleLease = nil
                }
            }
        }
    }

    func cancelDownloaderAssembly(_ workflowID: String, reply: @escaping (Bool, NSError?) -> Void) {
        queue.async {
            guard self.activeDownloaderAssemblyID == workflowID,
                  let executor = self.activeDownloaderAssemblyExecutor
            else {
                reply(false, nil)
                return
            }

            executor.cancel()
            reply(true, nil)
        }
    }

    func cleanupDownloaderSession(_ requestData: NSData, reply: @escaping (NSData?, NSError?) -> Void) {
        let lifecycleLease = HelperProcessLifecycle.shared.beginOperation()
        queue.async {
            defer { lifecycleLease.finish() }
            guard !self.disconnected, !HelperTargetRegistry.busy, self.activeExecutor == nil,
                  self.activeDownloaderAssemblyExecutor == nil,
                  !self.isRosettaInstallationActive else {
                let error = NSError(
                    domain: "macUSBHelper",
                    code: 409,
                    userInfo: [NSLocalizedDescriptionKey: "Helper realizuje już inne zadanie."]
                )
                reply(nil, error)
                return
            }

            let request: DownloaderCleanupRequestPayload
            do {
                request = try HelperXPCCodec.decode(DownloaderCleanupRequestPayload.self, from: requestData as Data)
            } catch {
                let err = NSError(
                    domain: "macUSBHelper",
                    code: 400,
                    userInfo: [NSLocalizedDescriptionKey: "Nieprawidłowe żądanie cleanupu downloadera: \(error.localizedDescription)"]
                )
                reply(nil, err)
                return
            }

            let sessionRootURL = URL(fileURLWithPath: request.sessionRootPath, isDirectory: true)
            let result: DownloaderCleanupResultPayload
            do {
                if FileManager.default.fileExists(atPath: sessionRootURL.path) {
                    try self.removeDownloaderSession(sessionRootURL)
                }
                if FileManager.default.fileExists(atPath: sessionRootURL.path) {
                    throw NSError(
                        domain: "macUSBHelper",
                        code: 500,
                        userInfo: [NSLocalizedDescriptionKey: "Katalog sesji nadal istnieje po cleanup: \(sessionRootURL.path)"]
                    )
                }
                result = DownloaderCleanupResultPayload(success: true, errorMessage: nil)
            } catch {
                result = DownloaderCleanupResultPayload(success: false, errorMessage: error.localizedDescription)
            }

            do {
                let encoded = try HelperXPCCodec.encode(result)
                reply(encoded as NSData, nil)
            } catch {
                let err = NSError(
                    domain: "macUSBHelper",
                    code: 500,
                    userInfo: [NSLocalizedDescriptionKey: "Nie udało się zakodować wyniku cleanupu: \(error.localizedDescription)"]
                )
                reply(nil, err)
            }
        }
    }

    /// Removes a download session as root only when it is the connection user's own session
    /// folder, through descriptors that do not follow symbolic links.
    private func removeDownloaderSession(_ sessionRootURL: URL) throws {
        guard let connectionUID = connection?.effectiveUserIdentifier else {
            HelperDiagnosticLogging.error("Downloader cleanup rejected: the XPC connection did not report its user.", stage: .downloader)
            throw NSError(
                domain: "macUSBHelper",
                code: 403,
                userInfo: [NSLocalizedDescriptionKey: "Downloader cleanup rejected: the requesting user could not be confirmed."]
            )
        }
        let canonicalSession: String
        do {
            canonicalSession = try DownloaderSessionPathPolicy.validateSessionRoot(sessionRootURL, ownerUID: connectionUID)
        } catch {
            HelperDiagnosticLogging.error("Downloader cleanup rejected: \(error).", stage: .downloader)
            throw NSError(
                domain: "macUSBHelper",
                code: 403,
                userInfo: [NSLocalizedDescriptionKey: "Downloader cleanup rejected: \(error)."]
            )
        }
        do {
            try DownloaderSessionRemoval.removeSession(canonicalPath: canonicalSession, ownerUID: connectionUID)
        } catch {
            HelperDiagnosticLogging.error("Downloader cleanup stopped: \(error).", stage: .downloader)
            throw NSError(
                domain: "macUSBHelper",
                code: 500,
                userInfo: [NSLocalizedDescriptionKey: "Downloader cleanup stopped: \(error)."]
            )
        }
        HelperDiagnosticLogging.info("Downloader session removed without following links: \(DiagnosticPath.name(canonicalSession)).", stage: .downloader)
    }

    func installRosetta(_ reply: @escaping (NSData?, NSError?) -> Void) {
        queue.async {
            guard !self.disconnected, !HelperTargetRegistry.busy, self.activeExecutor == nil,
                  self.activeDownloaderAssemblyExecutor == nil,
                  !self.isRosettaInstallationActive else {
                reply(
                    nil,
                    NSError(
                        domain: "macUSBHelper",
                        code: 409,
                        userInfo: [NSLocalizedDescriptionKey: "Helper realizuje już inne zadanie."]
                    )
                )
                return
            }

            do {
                try HelperRosettaInstaller.validateEnvironment()
            } catch {
                reply(nil, error as NSError)
                return
            }

            HelperTargetRegistry.otherWork = true
            self.isRosettaInstallationActive = true
            self.rosettaLifecycleLease = HelperProcessLifecycle.shared.beginOperation()
            DispatchQueue.global(qos: .userInitiated).async {
                let result = HelperRosettaInstaller.run()
                self.queue.async {
                    HelperTargetRegistry.otherWork = false
                    self.isRosettaInstallationActive = false
                    self.rosettaLifecycleLease?.finish()
                    self.rosettaLifecycleLease = nil
                    do {
                        reply(try HelperXPCCodec.encode(result) as NSData, nil)
                    } catch {
                        reply(
                            nil,
                            NSError(
                                domain: "macUSBHelper",
                                code: 500,
                                userInfo: [NSLocalizedDescriptionKey: "Nie udało się zakodować wyniku instalacji Rosetty."]
                            )
                        )
                    }
                }
            }
        }
    }

    func queryHealth(_ reply: @escaping (Bool, NSString) -> Void) {
        let uid = getuid()
        let euid = geteuid()
        let pid = getpid()
        reply(true, "Helper odpowiada poprawnie (uid=\(uid), euid=\(euid), pid=\(pid))" as NSString)
    }

    func queryCapabilities(_ reply: @escaping (NSData?, NSError?) -> Void) {
        do {
            let payload = HelperCapabilitiesPayload(
                capabilities: PrivilegedHelperServiceCapabilities.validatedCapabilities()
            )
            reply(try HelperXPCCodec.encode(payload) as NSData, nil)
        } catch {
            reply(
                nil,
                NSError(
                    domain: "macUSBHelper",
                    code: 503,
                    userInfo: [NSLocalizedDescriptionKey: "Capability macUSBoot jest niedostępna: \(macUSBootCapabilityErrorDescription(error))"]
                )
            )
        }
    }

    func handleClientDisconnection() {
        queue.async {
            self.connection = nil
            self.disconnected = true
            self.activeExecutor?.monitor.invalidate(.transport)
            self.activeDownloaderAssemblyExecutor?.cancel()
        }
    }

    private func macUSBootCapabilityErrorDescription(_ error: Error) -> String {
        if let failure = error as? HelperWorkflowWindowsMacUSBootFailure {
            return failure.diagnosticDescription
        }
        return error.localizedDescription
    }

    private func sendProgress(_ event: HelperProgressEventPayload) {
        guard let client = connection?.remoteObjectProxyWithErrorHandler({ _ in }) as? PrivilegedHelperClientXPCProtocol else {
            return
        }

        guard let encoded = try? HelperXPCCodec.encode(event) else {
            return
        }
        client.receiveProgressEvent(encoded as NSData)
    }

    private func sendResult(_ result: HelperWorkflowResultPayload) {
        guard let client = connection?.remoteObjectProxyWithErrorHandler({ _ in }) as? PrivilegedHelperClientXPCProtocol else {
            return
        }

        guard let encoded = try? HelperXPCCodec.encode(result) else {
            return
        }
        client.finishWorkflow(encoded as NSData)
    }

    private func sendDownloaderAssemblyProgress(_ event: DownloaderAssemblyProgressPayload) {
        guard let client = connection?.remoteObjectProxyWithErrorHandler({ _ in }) as? PrivilegedHelperClientXPCProtocol else {
            return
        }

        guard let encoded = try? HelperXPCCodec.encode(event) else {
            return
        }
        client.receiveDownloaderAssemblyProgress(encoded as NSData)
    }

    private func sendDownloaderAssemblyResult(_ result: DownloaderAssemblyResultPayload) {
        guard let client = connection?.remoteObjectProxyWithErrorHandler({ _ in }) as? PrivilegedHelperClientXPCProtocol else {
            return
        }

        guard let encoded = try? HelperXPCCodec.encode(result) else {
            return
        }
        client.finishDownloaderAssembly(encoded as NSData)
    }
}
