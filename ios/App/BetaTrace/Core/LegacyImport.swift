import Foundation

// Contract §3.6.1. Pure, LogicCheck-tested. ponytail: skeleton types; A implements the mapping table.
// Facts since the spec: device AI keys are suffixed ":guest-uid" — accept any ":<suffix>".

struct LegacyDexcom: Equatable, Sendable { var account: String; var region: String; var connectedAt: Date; var hadRememberedPassword: Bool }

struct LegacyData: Equatable {
    var meals: [Meal] = [], doses: [InsulinDose] = [], manualReadings: [GlucoseReading] = [], dexcomReadings: [GlucoseReading] = []
    var settings: Settings? = nil, aiProfile: AIProfile? = nil, chat: [ChatMessage] = [], insights: InsightsCache? = nil
    var favourites: [FavouriteMeal] = []
    var dexcom: LegacyDexcom? = nil
    var safetyNoticeSeen = false
    var unparsed: [String] = []          // raw JSON of records that could not be mapped at all (written to legacy/unparsed.json)
    var warnings: [String] = []
}

enum LegacyImport {
    /// Parses the WebView localStorage dump (key → JSON string). Never throws on one bad key; collects warnings.
    static func parse(_ localStorage: [String: String], widgetUnit: String? = nil) -> LegacyData {
        LegacyData(warnings: ["Legacy import not implemented yet"])
    }

    /// Accepts {"format":"betatrace-legacy-dump", localStorage, photos}. Photos returned as id → JPEG bytes.
    static func parseDumpFile(_ data: Data) throws -> (localStorage: [String: String], photos: [String: Data]) {
        struct Dump: Decodable { var format: String; var localStorage: [String: String]; var photos: [String: String]? }
        let d = try JSONDecoder().decode(Dump.self, from: data)
        guard d.format == "betatrace-legacy-dump" else { throw ValidationError(message: "This isn't a BetaTrace dump file.") }
        return (d.localStorage, (d.photos ?? [:]).compactMapValues { Data(base64Encoded: $0) })
    }
}
