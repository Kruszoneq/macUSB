import AppKit
import SwiftUI

/// Keeps the disk that stores the selected source file out of target selection.
/// Creating media erases its target, so that disk is shown in the target list
/// but can't be selected or handed off.
extension AnalysisLogic {
    /// True when `drive`, or the physical disk of an Option volume, stores the source file.
    func isSourceMediaTarget(_ drive: USBDrive) -> Bool {
        guard selectedFileUrl != nil else { return false }
        if sourceMedia.wholeDisks.contains(USBDriveLogic.wholeDiskName(from: drive.device)) { return true }
        let identity = usbDiscoveryState.snapshot?.verification[drive.selectionID]?.identity
            ?? usbDiscoveryPresentationState.snapshot?.verification[drive.selectionID]?.identity
        guard let parent = identity?.split(separator: ":").first.flatMap({ UInt64($0) }) else { return false }
        return sourceMedia.identities.contains(parent)
    }

    /// Resolves the disks that store the current source off the main thread.
    /// It runs when the source changes and with every target scan, so a
    /// reconnected disk is matched with its current registry identity.
    func refreshSourceMedia(reason: String) {
        sourceMediaProbeGeneration &+= 1
        let generation = sourceMediaProbeGeneration
        guard let sourceURL = selectedFileUrl else {
            applySourceMedia(.none, sourceURL: nil, reason: reason)
            return
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let media = USBSourceMediaProbe.media(storing: sourceURL)
            DispatchQueue.main.async {
                guard let self, self.sourceMediaProbeGeneration == generation,
                      self.selectedFileUrl == sourceURL else { return }
                self.applySourceMedia(media, sourceURL: sourceURL, reason: reason)
            }
        }
    }

    /// Publishes a probe result for the current source and clears a selection
    /// that the result blocks. Automatic clearing logs the change without an alert.
    func applySourceMedia(_ media: USBSourceMediaProbe.Media, sourceURL: URL?, reason: String) {
        guard sourceURL == selectedFileUrl else { return }
        if media != sourceMedia {
            sourceMedia = media
            let disks = media.wholeDisks.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            let blocked = selectableUSBTargets.filter { isSourceMediaTarget($0) }.map(\.device)
            log("Source media resolved: reason=\(reason), source=\(DiagnosticPath.name(sourceURL)), wholeDisks=\(disks), identities=\(media.identities.sorted()), unresolved=\(media.unresolvedPaths.map { DiagnosticPath.name($0) }), blockedTargets=\(blocked).", category: "USBSelection")
        }
        guard let selected = selectedDrive, isSourceMediaTarget(selected) else { return }
        log("Selected USB target cleared: device=\(selected.device) stores the source file \(DiagnosticPath.name(sourceURL)).", category: "USBSelection")
        withAnimation(.easeInOut(duration: 0.24)) {
            heldUSBDiscoveryPresentation = nil
            usbTargetReadiness = .noSelection
            selectedDriveSelectionID = nil
            checkCapacity()
        }
    }

    /// Deliberate selection of the source disk: keep the current selection and explain why.
    func presentSourceMediaTargetAlert(for drive: USBDrive) {
        guard !isUSBSelectionAlertPresented else { return }
        isUSBSelectionAlertPresented = true
        log("User attempted to select the USB target that stores the source file: device=\(drive.device), source=\(DiagnosticPath.name(selectedFileUrl)).", category: "USBSelection")
        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.alertStyle = .warning
        alert.messageText = String(localized: "analysis.usb.source_drive.title", table: "Analysis")
        alert.informativeText = String(localized: "analysis.usb.source_drive.message", table: "Analysis")
        alert.addButton(withTitle: String(localized: "analysis.action.ok", table: "Analysis"))
        let completion: (NSApplication.ModalResponse) -> Void = { [weak self] _ in
            self?.isUSBSelectionAlertPresented = false
        }
        if let window = NSApp.keyWindow { alert.beginSheetModal(for: window, completionHandler: completion) }
        else { completion(alert.runModal()) }
    }
}
