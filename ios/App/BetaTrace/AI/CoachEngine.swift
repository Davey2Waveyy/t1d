import Foundation
import Observation

// STUB (hour-1, §3.8). Owner E: real engine. API frozen.
enum CoachError: Error { case cancelled, contextFull, guardrail, refused, busy, unavailable, failed }   // AICore.describe codes

@MainActor @Observable final class CoachEngine {
    init() {}
    private(set) var status: AIAvailability = .checking

    /// AICore.status(); called on launch + scenePhase .active.
    func refreshStatus() { status = AIAvailability(rawValue: AICore.status()) ?? .modelNotReady }

    func isReady(_ p: AIProfile) -> Bool { p.enabled && status == .available }

    /// Streams a reply. onText gets completeSentences(snapshot) or DOSE_BLOCKED. One request at a time.
    func reply(to text: String, history: [ChatMessage], store: AppStore, onText: @escaping (String) -> Void) async throws -> (text: String, blocked: Bool) {
        throw CoachError.unavailable
    }

    func cancel() {}

    /// nil when < 2 safe points survive.
    func insights(store: AppStore) async throws -> Insights? { nil }
}
