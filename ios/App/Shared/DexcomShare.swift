import Foundation

// Dexcom Share client, shared by the app and the widget. Ported from betatrace-glucose.widget.js.

struct DexcomError: Error { let code: String }

enum DexcomShare {
    static let appID = "d89443d2-327c-4a6f-89e5-496bbb0317db" // public Share application id used by all Share clients

    private static func post(_ url: String, _ body: [String: Any]) async throws -> Data {
        var req = URLRequest(url: URL(string: url)!, timeoutInterval: 12)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("Dexcom Share/3.0.2.11", forHTTPHeaderField: "User-Agent")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let json = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)
        if let code = (json as? [String: Any])?["Code"] as? String { throw DexcomError(code: code) }
        if status >= 400 || json == nil { throw DexcomError(code: "HTTP \(status)") }
        return data
    }

    /// Dexcom answers logins with a bare JSON string ("uuid").
    private static func string(_ data: Data) -> String? {
        (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) as? String
    }

    static func login(base: String, _ l: DexcomLogin) async throws -> String {
        let general = "\(base)/ShareWebServices/Services/General"
        // Dexcom answers some rejected logins with the all-zero UUID instead of an error code: treat it as a bad password.
        let rejected = DexcomError(code: "AccountPasswordInvalid")
        guard let accountId = string(try await post("\(general)/AuthenticatePublisherAccount",
            ["accountName": l.accountName, "password": l.password, "applicationId": appID])) else { throw DexcomError(code: "Dexcom login failed") }
        if accountId.hasPrefix("00000000-") { throw rejected }
        guard let sid = string(try await post("\(general)/LoginPublisherAccountById",
            ["accountId": accountId, "password": l.password, "applicationId": appID])) else { throw DexcomError(code: "Dexcom login failed") }
        if sid.hasPrefix("00000000-") { throw rejected }
        return sid
    }

    static func latest(base: String, sessionId: String, minutes: Int = 180, maxCount: Int = 36) async throws -> Data {
        try await post("\(base)/ShareWebServices/Services/Publisher/ReadPublisherLatestGlucoseValues?sessionId=\(sessionId)&minutes=\(minutes)&maxCount=\(maxCount)", [:])
    }
}
