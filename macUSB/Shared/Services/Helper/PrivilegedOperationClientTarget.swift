import Foundation

/// Mutable handshake state is confined to the main queue. Handler lookup and
/// terminal removal also use the client lock, since XPC delivers off-main.
final class ClientTargetRun {
    let id: String
    let monitor: USBTargetMonitor
    let lost: () -> Void
    let timeout: () -> Void
    var recovering = false
    var acknowledged = false

    init(id: String, monitor: USBTargetMonitor, lost: @escaping () -> Void, timeout: @escaping () -> Void) {
        self.id = id
        self.monitor = monitor
        self.lost = lost
        self.timeout = timeout
    }
}

extension PrivilegedOperationClient {
    func startWorkflow(monitor: USBTargetMonitor, onTransportLoss: @escaping () -> Void,
                       onTimeout: @escaping () -> Void, request: HelperWorkflowRequestPayload,
                       logWorkflow: AppLogging.Workflow, onEvent: @escaping EventHandler,
                       onCompletion: @escaping CompletionHandler, onStartError: @escaping (String) -> Void,
                       onStarted: @escaping (String) -> Void) {
        let envelope = HelperTargetRequest(target: monitor.target, execution: UUID(), request: request)
        let id = envelope.id
        let run = ClientTargetRun(id: id, monitor: monitor, lost: onTransportLoss, timeout: onTimeout)
        let owner = ensureConnection()
        let incompatible = String(localized: "summary.windows.error.helper_refresh_failed", table: "Summary")
        var pending = true
        func failPreflight() {
            guard pending else { return }
            pending = false
            onStartError("usb.target.incompatible")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { failPreflight() }
        guard let proxy = owner.remoteObjectProxyWithErrorHandler({ _ in
            DispatchQueue.main.async {
                if pending { failPreflight() } else { self.recoverTarget(run) }
            }
        }) as? PrivilegedHelperToolXPCProtocol else { failPreflight(); return }

        proxy.queryCapabilities { data, error in
            DispatchQueue.main.async {
                guard pending else { return }
                guard error == nil, let data,
                      let caps = try? HelperXPCCodec.decode(HelperCapabilitiesPayload.self, from: data as Data),
                      caps.capabilities.contains(HelperTargetRequest.capability),
                      request.windowsBootMode != .bios || caps.capabilities.contains(Self.windowsMacUSBootCapability),
                      request.workflowKind != .standard || caps.capabilities.contains(HelperCreateInstallMediaVerificationPayload.capability),
                      let payload = try? HelperXPCCodec.encode(envelope),
                      monitor.check(original: true) else { failPreflight(); return }
                self.lock.lock()
                guard self.connection === owner, self.targetRun == nil else {
                    self.lock.unlock()
                    failPreflight()
                    return
                }
                pending = false
                self.targetRun = run
                self.eventHandlers[id] = onEvent
                self.completionHandlers[id] = onCompletion
                self.workflowLogWorkflows[id] = logWorkflow
                self.registerWorkflowActivityLocked(workflowID: id, logWorkflow: logWorkflow)
                self.lock.unlock()
                let replyHandler: (NSString?, NSError?) -> Void = { reply, error in
                    DispatchQueue.main.async {
                        guard self.lock.withLock({ self.targetRun === run }) else { return }
                        run.acknowledged = true
                        if let error, error.domain == "macUSBHelper" || error.domain == "macUSB.target" {
                            self.lock.lock()
                            guard self.targetRun === run else { self.lock.unlock(); return }
                            self.targetRun = nil
                            self.eventHandlers[id] = nil
                            self.completionHandlers[id] = nil
                            self.workflowLogWorkflows[id] = nil
                            let token = self.workflowActivityTokens.removeValue(forKey: id)
                            self.lock.unlock()
                            token?.finish()
                            if error.domain == "macUSB.target", error.code == 422 {
                                AppLogging.error("Helper rejected USB work directory: execution=\(id).", stage: .usb, workflow: logWorkflow)
                                onStartError(String(localized: "creator.error.helper_not_ready", table: "Creator"))
                                return
                            }
                            if error.domain == "macUSB.target", error.code == 423 {
                                AppLogging.error("Helper rejected USB request: the target stores the source file, execution=\(id).", stage: .usb, workflow: logWorkflow)
                                onStartError(String(localized: "creator.error.source_on_target", table: "Creator"))
                                return
                            }
                            AppLogging.error("Helper rejected USB request: execution=\(id), domain=\(error.domain), code=\(error.code).", stage: .usb, workflow: logWorkflow)
                            if error.domain == "macUSB.target", error.code == 412 { monitor.invalidate(.identity) }
                            onStartError(incompatible)
                        } else if reply as String? != id {
                            self.recoverTarget(run)
                        } else {
                            AppLogging.info("Helper accepted USB workflow: \(id).", stage: .usb, workflow: logWorkflow)
                        }
                    }
                }
                guard monitor.submit({ proxy.startMonitoredWorkflow(payload as NSData, reply: replyHandler) }) else {
                    replyHandler(nil, NSError(domain: "macUSB.target", code: 412))
                    return
                }
                onStarted(id)
                DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
                    if !run.acknowledged { self.recoverTarget(run) }
                }
            }
        }
    }

    func targetLost(_ id: String, reason: String, stage: String, modified: Bool) {
        guard let run = lock.withLock({ targetRun }), id == run.id,
              let loss = USBTargetLoss(rawValue: reason) else { return }
        run.monitor.invalidate(loss, evidence: (stage, modified))
    }

    func invalidateTarget(_ id: String) {
        guard let (owner, run) = lock.withLock({ () -> (NSXPCConnection, ClientTargetRun)? in
            guard let targetRun, targetRun.id == id, !targetRun.recovering, let connection else { return nil }
            return (connection, targetRun)
        }) else { return }
        let proxy = owner.remoteObjectProxyWithErrorHandler { _ in owner.invalidate() }
        (proxy as? PrivilegedHelperToolXPCProtocol)?.invalidateTarget(id, reason: (run.monitor.loss ?? .identity).rawValue)
    }

    func recoverTarget(_ run: ClientTargetRun) {
        guard !run.recovering, lock.withLock({ targetRun === run }) else { return }
        run.recovering = true
        AppLogging.error("Waiting for USB terminal evidence: execution=\(run.id).", stage: .usb)
        run.lost()
        // Discard the owner even for a missing reply. Its disconnect handler
        // stops the executor. Subsequent proxies can only query this execution.
        let old = lock.withLock { () -> NSXPCConnection? in
            defer { connection = nil }
            return connection
        }
        old?.invalidate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
            if self.lock.withLock({ self.targetRun === run }) {
                AppLogging.error("USB stop unconfirmed after 15 seconds: execution=\(run.id).", stage: .usb)
                run.timeout()
            }
        }
        pollTarget(run)
    }

    private func pollTarget(_ run: ClientTargetRun) {
        guard lock.withLock({ targetRun === run }) else { return }
        let proxy = helperProxy { _ in }
        proxy?.targetStatus(run.id) { data in
            guard let data, let state = try? HelperXPCCodec.decode(HelperTargetStatus.self, from: data as Data),
                  state.id == run.id, state.phase == .finished, var result = state.result,
                  result.workflowID == run.id else { return }
            result.loss = result.loss ?? .transport
            if let encoded = try? HelperXPCCodec.encode(result) { self.finishWorkflow(encoded as NSData) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.pollTarget(run) }
    }
}
