import Foundation

/// Strongly-typed internal EventBus decoupling telemetry, hooks, window arbitration,
/// CDP web bridge, desktop pet window, and menu bar UI.
enum AppEvent {
    case configUpdated(PetConfig)
    case webConfigPatchRequested([String: Any])
    case playPianoNotes([[Int]])
    case typingStatsBatch(keystrokes: Int, typedChars: Int)
    case uiTurnCompleted
    case statsRefreshRequested(forceQuota: Bool)
    case webBootstrapRequested
    case hookReceived(AgentHookEvent)
    case metricsUpdated(ConversationMetrics)
    case officialQuotaUpdated(OfficialGeminiQuota)
    case bridgeStateChanged(connected: Bool, statusText: String)
    case awaitingUserAction(kind: String) // "permission" | "question" | "cleared"
    case activeCascadeChanged(String)
    case previewMoodRequested(PetMood)
    case activateHostRequested(HostAppKind)
    case availableUpdateDetected(String)
    case checkForUpdatesRequested
    case openCustomImporterRequested
    case renameCustomPetRequested(id: String, name: String)
    case deleteCustomPetRequested(id: String)
    case previewCustomImportRequested(mode: String, images: [String])
    case saveCustomImportRequested(name: String, frames: [String: String], flips: [String])
    case uninstallAppRequested
}

final class EventBus {
    typealias Handler = (AppEvent) -> Void
    private var subscribers: [UUID: Handler] = [:]

    @discardableResult
    func subscribe(_ handler: @escaping Handler) -> UUID {
        let id = UUID()
        subscribers[id] = handler
        return id
    }

    func unsubscribe(_ id: UUID) {
        subscribers.removeValue(forKey: id)
    }

    func publish(_ event: AppEvent) {
        if Thread.isMainThread {
            for handler in subscribers.values {
                handler(event)
            }
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                for handler in self.subscribers.values {
                    handler(event)
                }
            }
        }
    }
}
