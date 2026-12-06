import Foundation
import Observation

/// AICore.describe codes.
enum CoachError: Error {
    case cancelled, contextFull, guardrail, refused, busy, unavailable, failed
    init(_ error: Error) {
        if let e = error as? CoachError { self = e; return }
        switch AICore.describe(error).code {
        case "cancelled": self = .cancelled
        case "contextFull": self = .contextFull
        case "guardrail": self = .guardrail
        case "refused": self = .refused
        case "busy": self = .busy
        case "unavailable": self = .unavailable
        default: self = .failed
        }
    }
}

/// The on-device coach (§3.8). Builds fresh instructions from the DATA summary per call, runs one model request
/// at a time, and applies the dose-advice filter to every streamed snapshot, the final text and every insight.
// ponytail: stateless LanguageModelSession per call (AICore), as the Capacitor app did. Keep one session per chat if latency hurts.
@MainActor @Observable final class CoachEngine {
    init() {}
    private(set) var status: AIAvailability = .checking

    @ObservationIgnored private var tail: Task<Void, Never>?        // serial chain: one model request at a time
    @ObservationIgnored private var cancelChat: (() -> Void)?

    /// AICore.status(); called on launch + scenePhase .active.
    func refreshStatus() { status = AIAvailability(rawValue: AICore.status()) ?? .modelNotReady }

    func isReady(_ p: AIProfile) -> Bool { p.enabled && status == .available }

    /// DATA block for the store, built off the main actor (14 days of 5-min readings plus a meal-response scan).
    func summary(_ store: AppStore, maxChars: Int = DataSummary.maxChars) async -> DataSummary.Result {
        let input = Self.input(store)
        return await Task.detached(priority: .userInitiated) { DataSummary.build(input, maxChars: maxChars) }.value
    }

    /// Streams a reply. onText gets completeSentences(snapshot) or doseBlocked. One request at a time (serial).
    /// contextFull is retried once with the last 2 turns and DATA cut to 2400 chars; a second contextFull is thrown.
    /// Throws CoachError.
    func reply(to text: String, history: [ChatMessage], store: AppStore, onText: @escaping (String) -> Void) async throws -> (text: String, blocked: Bool) {
        let profile = store.aiProfile, unit = store.settings.unit
        let summary = await summary(store).text
        let task = enqueue { [unowned self] in
            do {
                return try await self.stream(CoachPrompts.instructions(profile, summary: summary, unit: unit),
                                             CoachPrompts.chatPrompt(history, newText: text), onText: onText)
            } catch CoachError.contextFull {
                return try await self.stream(CoachPrompts.instructions(profile, summary: String(summary.prefix(2400)), unit: unit),
                                             CoachPrompts.chatPrompt(Array(history.suffix(2)), newText: text), onText: onText)
            }
        }
        cancelChat = { task.cancel() }
        defer { cancelChat = nil }
        do {
            let result = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
            return (result.0, result.1)
        } catch { throw CoachError(error) }
    }

    /// Stops the current chat reply (the caller then gets CoachError.cancelled).
    func cancel() { cancelChat?() }

    /// nil when < 2 safe points survive. Throws CoachError.
    func insights(store: AppStore) async throws -> Insights? {
        let profile = store.aiProfile, unit = store.settings.unit
        let summary = await summary(store).text
        let task = enqueue { () async throws -> Insights? in
            do {
                let raw = try await AICore.insights(instructions: CoachPrompts.instructions(profile, summary: summary, unit: unit),
                                                    prompt: CoachPrompts.insightsPrompt)
                return CoachPrompts.filterInsights(Insights(headline: raw.headline, points: raw.points.map {
                    InsightPoint(text: $0.text, kind: InsightPoint.Kind(rawValue: $0.kind) ?? .info)
                }))
            } catch { throw CoachError(error) }
        }
        do { return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() } }
        catch { throw CoachError(error) }
    }

    // MARK: Internals

    private func enqueue<T: Sendable>(_ work: @escaping @MainActor () async throws -> T) -> Task<T, Error> {
        let prev = tail
        let task = Task { @MainActor () async throws -> T in
            await prev?.value
            try Task.checkCancellation()
            return try await work()
        }
        tail = Task { _ = try? await task.value }
        return task
    }

    /// One streamed model call. Snapshots arrive through an AsyncStream so filtering and onText run on the main actor.
    private func stream(_ instructions: String, _ prompt: String, onText: @escaping (String) -> Void) async throws -> (String, Bool) {
        // Snapshots are cumulative, so keeping only the newest loses nothing the filter needs to see.
        let (snaps, sink) = AsyncStream.makeStream(of: String.self, bufferingPolicy: .bufferingNewest(1))
        let gen = Task.detached { () async throws -> String in
            defer { sink.finish() }
            return try await AICore.chat(instructions: instructions, prompt: prompt) { sink.yield($0) }
        }
        return try await withTaskCancellationHandler {
            for await s in snaps {
                if CoachPrompts.isDoseAdvice(s) {
                    gen.cancel()
                    onText(CoachPrompts.doseBlocked)
                    return (CoachPrompts.doseBlocked, true)
                }
                onText(CoachPrompts.completeSentences(s))
            }
            let text: String
            do { text = try await gen.value } catch { throw CoachError(error) }
            try Task.checkCancellation()
            if CoachPrompts.isDoseAdvice(text) { onText(CoachPrompts.doseBlocked); return (CoachPrompts.doseBlocked, true) }
            return (text, false)
        } onCancel: { gen.cancel() }
    }

    private static func input(_ store: AppStore) -> SummaryInput {
        let now = Date.now
        // ponytail: the summary only reads 14 days (+2 h of meal response); pre-filtering 90 days of Dexcom keeps it fast.
        let since = now.addingTimeInterval(-15 * 86400)
        return SummaryInput(glucose: store.readings.filter { $0.recordedAt >= since },
                            meals: store.meals.filter { $0.loggedAt >= since },
                            doses: store.doses.filter { $0.loggedAt >= since },
                            settings: store.settings, timeZone: .current, now: now)
    }
}
