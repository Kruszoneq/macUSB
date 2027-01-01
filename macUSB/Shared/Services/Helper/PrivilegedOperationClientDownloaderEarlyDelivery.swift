import Foundation

/// Downloader assembly events and results that reach the app before their workflow is registered.
///
/// The helper starts assembly right after it replies with the workflow ID, while the app
/// registers the workflow's handlers only when that reply reaches the main queue. The first
/// progress events, or the result of a request the helper refuses at once, can therefore
/// arrive first. They are kept here, in arrival order, and delivered right after registration.
struct DownloaderAssemblyEarlyDelivery {
    static let maximumEventsPerWorkflow = 256
    static let maximumWorkflows = 8

    private var events: [String: [DownloaderAssemblyProgressPayload]] = [:]
    private var results: [String: DownloaderAssemblyResultPayload] = [:]
    /// Workflow IDs in the order they were first seen; the oldest is dropped past the limit.
    private var workflowOrder: [String] = []

    mutating func add(_ event: DownloaderAssemblyProgressPayload) {
        track(event.workflowID)
        var workflowEvents = events[event.workflowID] ?? []
        guard workflowEvents.count < Self.maximumEventsPerWorkflow else { return }
        workflowEvents.append(event)
        events[event.workflowID] = workflowEvents
    }

    mutating func add(_ result: DownloaderAssemblyResultPayload) {
        track(result.workflowID)
        results[result.workflowID] = result
    }

    /// Returns and forgets everything kept for `workflowID`.
    mutating func take(
        _ workflowID: String
    ) -> (events: [DownloaderAssemblyProgressPayload], result: DownloaderAssemblyResultPayload?) {
        workflowOrder.removeAll { $0 == workflowID }
        return (events.removeValue(forKey: workflowID) ?? [], results.removeValue(forKey: workflowID))
    }

    mutating func removeAll() {
        events.removeAll()
        results.removeAll()
        workflowOrder.removeAll()
    }

    private mutating func track(_ workflowID: String) {
        guard !workflowOrder.contains(workflowID) else { return }
        workflowOrder.append(workflowID)
        while workflowOrder.count > Self.maximumWorkflows {
            let dropped = workflowOrder.removeFirst()
            events.removeValue(forKey: dropped)
            results.removeValue(forKey: dropped)
        }
    }
}
