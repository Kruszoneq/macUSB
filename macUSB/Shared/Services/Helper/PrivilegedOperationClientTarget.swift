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
            onStartError(incompatible)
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
                proxy.startMonitoredWorkflow(payload as NSData) { reply, error in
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
                            if error.code == 412 { monitor.invalidate(.identity) }
                            onStartError(incompatible)
                        } else if reply as String? != id { self.recoverTarget(run) }
                    }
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
        run.monitor.invalidate(loss)
    }

    func invalidateTarget(_ id: String) {
        guard let owner = lock.withLock({ targetRun?.id == id ? connection : nil }) else { return }
        let proxy = owner.remoteObjectProxyWithErrorHandler { _ in owner.invalidate() }
        (proxy as? PrivilegedHelperToolXPCProtocol)?.invalidateTarget(id)
    }

    func recoverTarget(_ run: ClientTargetRun) {
        guard !run.recovering, lock.withLock({ targetRun === run }) else { return }
        run.recovering = true
        run.lost()
        // Discard the owner even for a missing reply. Its disconnect handler
        // stops the executor. Subsequent proxies can only query this execution.
        let old = lock.withLock { () -> NSXPCConnection? in
            defer { connection = nil }
            return connection
        }
        old?.invalidate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
            if self.lock.withLock({ self.targetRun === run }) { run.timeout() }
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
