import Foundation

// STUB (hour-1). Owner E: verbatim port per §4.10. Foundation only (LogicCheck). AIAvailability lives here (statusFix keys on it).
enum AIAvailability: String { case checking, available, unsupportedLanguage, deviceNotEligible, appleIntelligenceNotEnabled, modelNotReady, osTooOld }

enum CoachPrompts {
    static let starters = ["What patterns do you see this week?", "How did this week go?", "When do I tend to go high?", "Which meals spike me most?", "Anything I should log more of?"]
    static let statusFix: [AIAvailability: String] = [
        .appleIntelligenceNotEnabled: "Turn on Apple Intelligence in Settings › Apple Intelligence & Siri, then come back.",
        .modelNotReady: "Apple Intelligence is still downloading. Keep your iPhone on Wi-Fi and charging, then check again.",
        .deviceNotEligible: "This iPhone doesn’t support Apple Intelligence.",
        .unsupportedLanguage: "Apple Intelligence doesn’t support your iPhone’s language yet.",
        .osTooOld: "Needs iOS 26 or later.",
    ]
}
