import Foundation
import Vision
import FoundationModels

// On-device AI (Foundation Models + Vision). Foundation-only, so scripts/ios-check-logic.sh can compile it on macOS.
// ponytail: stateless pipe; every call builds a fresh LanguageModelSession. CoachEngine owns prompts, history and safety.
// Ceiling: the instructions prefix is re-read each turn; keep a session per chat if that latency hurts.
enum AICore {
    /// An AIAvailability raw value.
    static func status() -> String {
        guard #available(iOS 26.0, macOS 26.0, *) else { return "osTooOld" }
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available: return model.supportsLocale() ? "available" : "unsupportedLanguage"
        case .unavailable(.deviceNotEligible): return "deviceNotEligible"
        case .unavailable(.appleIntelligenceNotEnabled): return "appleIntelligenceNotEnabled"
        case .unavailable(.modelNotReady): return "modelNotReady"
        @unknown default: return "modelNotReady" // future reason: treat as transient; re-checked on foreground
        }
    }

    /// Maps an error to a CoachError code (plus a detail message).
    static func describe(_ error: Error) -> (code: String, message: String) {
        if error is CancellationError { return ("cancelled", "cancelled") }
        if #available(iOS 26.0, macOS 26.0, *), let e = error as? LanguageModelSession.GenerationError {
            switch e {
            case .exceededContextWindowSize: return ("contextFull", "contextFull")
            case .guardrailViolation: return ("guardrail", "guardrail")
            case .refusal: return ("refused", "refused")
            case .assetsUnavailable: return ("unavailable", "modelNotReady")
            case .unsupportedLanguageOrLocale: return ("unavailable", "unsupportedLanguage")
            case .rateLimited, .concurrentRequests: return ("busy", "busy")
            default: break
            }
        }
        return ("failed", error.localizedDescription)
    }

    /// Contract: up to 8 labels, confidence >= 0.1, highest first.
    static func topLabels(_ all: [(String, Float)]) -> [(String, Float)] {
        Array(all.filter { $0.1 >= 0.1 }.sorted { $0.1 > $1.1 }.prefix(8))
    }

    @available(iOS 18.0, macOS 15.0, *)
    static func foodLabels(_ data: Data) async throws -> [(String, Float)] {
        let obs = try await ClassifyImageRequest().perform(on: data)
        return topLabels(obs.map { ($0.identifier, $0.confidence) })
    }

    /// onText gets the full text so far on each snapshot (replace, don't append).
    @available(iOS 26.0, macOS 26.0, *)
    static func chat(instructions: String, prompt: String, onText: (String) -> Void) async throws -> String {
        let session = LanguageModelSession(instructions: instructions)
        let stream = session.streamResponse(to: prompt, options: GenerationOptions(temperature: 0.7, maximumResponseTokens: 350))
        var text = ""
        for try await snap in stream {
            try Task.checkCancellation()
            text = snap.content
            onText(text)
        }
        try Task.checkCancellation()
        return text
    }

    @available(iOS 26.0, macOS 26.0, *)
    static func insights(instructions: String, prompt: String) async throws -> AIInsights {
        try await LanguageModelSession(instructions: instructions)
            .respond(to: prompt, generating: AIInsights.self, options: GenerationOptions(temperature: 0.4, maximumResponseTokens: 300))
            .content
    }
}

@available(iOS 26.0, macOS 26.0, *)
@Generable struct AIInsightPoint {
    @Guide(description: "One sentence under 140 characters that cites a specific number from DATA")
    var text: String
    @Guide(description: "good = going well, watch = worth keeping an eye on, info = neutral pattern", .anyOf(["good", "watch", "info"]))
    var kind: String
}

@available(iOS 26.0, macOS 26.0, *)
@Generable struct AIInsights {
    @Guide(description: "One-line takeaway under 60 characters, in sentence case like a text message, with no date")
    var headline: String
    @Guide(description: "Two or three observations", .minimumCount(2), .maximumCount(3))
    var points: [AIInsightPoint]
}
