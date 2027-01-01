import Foundation
import SwiftUI

extension AnalysisLogic {
    /// Final read-only identity/capacity check at the analysis handoff boundary.
    /// It uses no subprocess and adds no normal-flow prompt or visible control.
    /// A current registry identity is required in addition to the presentation
    /// cache, including when another child is holding the discovery runner slot.
    func confirmUSBTargetForHandoff(_ proceed: @escaping (USBTargetMonitor) -> Void) {
        guard usbDiscoveryState.admissionRequest == nil else { return }
        checkCapacity()
        guard let drive = selectedDriveForInstallation,
              let selected = selectedDrive,
              let expectedIdentity = selectedTargetIdentity,
              let required = usbTargetCapacityRequirement?.minimumBytes else { return }
        let request = UUID()
        let parts = expectedIdentity.split(separator: ":")
        guard parts.count == (selected.isWholeDiskTarget ? 1 : 2),
              let parentID = UInt64(parts[0]) else { return }
        var volume: USBTargetIdentity.Volume?
        if !selected.isWholeDiskTarget {
            guard let id = UInt64(parts[1]) else { return }
            volume = .init(bsd: selected.device, id: id, path: selected.url.path)
        }
        let monitor = USBTargetMonitor(.init(attempt: request, disk: USBDriveLogic.wholeDiskName(from: drive.device),
                                             id: parentID, volume: volume))
        let generation = physicalDriveRefreshGeneration
        let sourceURL = selectedFileUrl
        usbDiscoveryState.admissionRequest = USBAdmissionRequest(id: request)
        log("USB handoff verification started: generation=\(generation), request=\(request), device=\(selected.device), identity=\(expectedIdentity), required=\(required) B.", category: "USBSelection")
        monitor.observe { [weak self] reason in
            DispatchQueue.main.async {
                guard let self, self.usbDiscoveryState.admissionRequest?.id == request,
                      self.selectedDrive?.selectionID == selected.selectionID,
                      self.isDriveRefreshVisible else { return }
                self.usbDiscoveryState.admissionRequest = nil
                self.usbTargetReadiness = .unverified(.identityUnavailable)
                self.log("USB admission interrupted: attempt=\(request), reason=\(reason.rawValue).", category: "USBSelection")
                CreatorTargetAlert.notifyIfInactive(reason, attempt: request)
                CreatorTargetAlert.present(reason, attempt: request)
            }
        }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let sourceMedia = sourceURL.map { USBSourceMediaProbe.media(storing: $0) } ?? .none
            let armed = monitor.start()
            let whole = USBDriveLogic.wholeDiskName(from: drive.device)
            let parent = USBDiscoveryRegistryProbe.media(named: whole)
            let expectedParent = expectedIdentity.components(separatedBy: ":").first
            let readiness: USBTargetReadiness
            if !armed || parent.map({ String($0.identity) }) != expectedParent {
                readiness = .unverified(parent == nil ? .identityUnavailable : .identityChanged)
            } else if drive.mediaKind == .sdCard, parent?.mediaKind != .sdCard || parent?.removable != true {
                readiness = .unverified(.incompleteData)
            } else if selected.isWholeDiskTarget {
                if let actual = parent?.capacityBytes {
                    readiness = actual >= required ? .ready(required: required, actual: actual) : .insufficient(required: required, actual: actual)
                } else { readiness = .unverified(.capacityUnavailable) }
            } else {
                let media = USBDiscoveryRegistryProbe.media(named: selected.device, whole: false)
                let identity = media.flatMap { media in expectedParent.map { "\($0):\(media.identity)" } }
                if identity != expectedIdentity || USBDriveLogic.getBSDName(from: selected.url) != selected.device {
                    readiness = .unverified(.identityUnavailable)
                } else if USBDriveLogic.detectPartitionScheme(forBSDName: whole) != .gpt || USBDriveLogic.detectFileSystemFormat(forVolumeURL: selected.url) != .hfsPlus {
                    readiness = .unverified(.incompleteData)
                } else if let values = try? selected.url.resourceValues(forKeys: [.volumeTotalCapacityKey]), let actual = values.volumeTotalCapacity, actual > 0 {
                    let actual = Int64(actual)
                    readiness = actual >= required ? .ready(required: required, actual: actual) : .insufficient(required: required, actual: actual)
                } else { readiness = .unverified(.capacityUnavailable) }
            }
            let confirmedAt = ProcessInfo.processInfo.systemUptime
            DispatchQueue.main.async {
                guard let self else { return }
                guard let pending = self.usbDiscoveryState.admissionRequest, pending.id == request else {
                    self.log("USB handoff verification discarded: request=\(request), reason=lifecycle cancellation.", category: "USBSelection")
                    return
                }
                self.usbDiscoveryState.admissionRequest = nil
                guard !pending.isCancelled else {
                    self.log("USB handoff verification discarded: request=\(request), reason=lifecycle cancellation.", category: "USBSelection")
                    return
                }
                guard self.isDriveRefreshVisible, NSApp.isActive,
                      self.selectedDrive?.selectionID == selected.selectionID,
                      self.selectedTargetIdentity == expectedIdentity,
                      self.usbTargetCapacityRequirement?.minimumBytes == required else {
                    self.log("USB handoff verification discarded: request=\(request), reason=selection, source or lifecycle changed.", category: "USBSelection")
                    return
                }
                // Re-resolve the source disk at the handoff boundary; a match clears the selection.
                self.applySourceMedia(sourceMedia, sourceURL: sourceURL, reason: "handoff verification")
                guard self.selectedDrive?.selectionID == selected.selectionID else {
                    self.log("USB handoff blocked: request=\(request), device=\(selected.device) stores the source file.", category: "USBSelection")
                    return
                }
                self.checkCapacity()
                // A whole-enumeration failure received during the check still
                // invalidates the old snapshot. Never overwrite that block.
                guard self.usbTargetReadiness.isReady else {
                    self.log("USB handoff blocked: request=\(request), current readiness=\(self.usbTargetReadiness).", category: "USBSelection")
                    return
                }
                let previous = self.usbTargetReadiness
                withAnimation(.easeInOut(duration: 0.24)) {
                    // Keep the evidence and readiness consistent. In particular,
                    // reselecting a target must not restore a failed handoff from
                    // the scan's older capacity/identity evidence.
                    if let snapshot = self.usbDiscoveryState.snapshot {
                        var verification = snapshot.verification
                        let capacity: Result<Int64, USBDiscoveryProblem>
                        switch readiness {
                        case .ready(_, let actual), .insufficient(_, let actual): capacity = .success(actual)
                        case .unverified(let problem): capacity = .failure(problem)
                        default: capacity = .failure(.incompleteData)
                        }
                        verification[selected.selectionID] = USBTargetVerification(identity: expectedIdentity, capacity: capacity, confirmedAt: readiness.problem == nil ? confirmedAt : snapshot.verification[selected.selectionID]?.confirmedAt)
                        var issues = snapshot.issues.filter { $0.device != selected.device }
                        if let problem = readiness.problem { issues.append(USBDiscoveryIssue(device: selected.device, problem: problem)) }
                        self.usbDiscoveryState.snapshot = USBDiscoverySnapshot(
                            physicalDrives: snapshot.physicalDrives, optionDrives: snapshot.optionDrives,
                            verification: verification, issues: issues, allowExternalDrives: snapshot.allowExternalDrives
                        )
                    }
                    self.usbTargetReadiness = readiness
                }
                self.log("USB handoff verification completed: request=\(request), device=\(selected.device), previous=\(previous), result=\(readiness).", category: "USBSelection")
                if readiness.isReady && monitor.check(original: true) {
                    proceed(monitor)
                } else if monitor.loss != nil {
                    self.usbTargetReadiness = .unverified(.identityUnavailable)
                    let reason = monitor.loss ?? .identity
                    CreatorTargetAlert.present(reason, attempt: request)
                    CreatorTargetAlert.notifyIfInactive(reason, attempt: request)
                }
            }
        }
    }
}
