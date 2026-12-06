import Foundation

// Dexcom Share client + the widget's cache/lockout guard. Ported from betatrace-glucose.widget.js.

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

    static func latest(base: String, sessionId: String) async throws -> Data {
        try await post("\(base)/ShareWebServices/Services/Publisher/ReadPublisherLatestGlucoseValues?sessionId=\(sessionId)&minutes=180&maxCount=36", [:])
    }
}

enum GlucoseLoad {
    case noConfig
    case signInAgain(String)                  // Dexcom rejected the login: never retried until the config changes
    case readings([Reading], offline: Bool)
    case failed(String)
}

/// Every widget family/instance asks for a timeline in parallel; share one load (and one Dexcom login) between them.
actor GlucoseCoalescer {
    static let shared = GlucoseCoalescer()
    private var task: Task<GlucoseLoad, Never>?
    private var key = ""
    private var startedAt = Date.distantPast

    func load(_ config: WidgetConfig) async -> GlucoseLoad {
        if let task, key == config.dexcomHash, Date().timeIntervalSince(startedAt) < 60 { return await task.value }
        let t = Task { await GlucoseLoader.load(config) }
        task = t; key = config.dexcomHash; startedAt = Date()
        return await t.value
    }
}

enum GlucoseLoader {
    // The widget's own cache (extension container), not shared with the app.
    private static let d = UserDefaults.standard
    private enum K {
        static let sid = "dexcom.sid", sidHash = "dexcom.sidHash"
        static let failHash = "dexcom.authFailHash", failCode = "dexcom.authFailCode"
        static let raw = "dexcom.raw", rawHash = "dexcom.rawHash"
    }

    static func load(_ config: WidgetConfig) async -> GlucoseLoad {
        guard let login = config.dexcom else { return .noConfig }
        let hash = config.dexcomHash
        if d.string(forKey: K.failHash) == hash { return .signInAgain(d.string(forKey: K.failCode) ?? "") }
        let base = GlucoseLogic.regionBase[login.region] ?? GlucoseLogic.regionBase["ous"]!

        do {
            var sid = d.string(forKey: K.sidHash) == hash ? d.string(forKey: K.sid) : nil
            if sid == nil { sid = try await freshSession(base, login, hash) }
            var raw: Data
            do { raw = try await DexcomShare.latest(base: base, sessionId: sid!) }
            catch let e as DexcomError where GlucoseLogic.isSessionError(e.code) {
                // session expired: exactly one fresh login
                raw = try await DexcomShare.latest(base: base, sessionId: try await freshSession(base, login, hash))
            }
            guard let rs = GlucoseLogic.parseReadings(raw), !rs.isEmpty else { return cached(hash) ?? .failed("No readings in the last 3 h") }
            d.set(raw, forKey: K.raw); d.set(hash, forKey: K.rawHash)
            return .readings(rs, offline: false)
        } catch let e as DexcomError where GlucoseLogic.isAuthError(e.code) {
            d.set(hash, forKey: K.failHash); d.set(e.code, forKey: K.failCode)
            d.removeObject(forKey: K.sid)
            return .signInAgain(e.code)
        } catch {
            return cached(hash) ?? .failed("Can't reach Dexcom")
        }
    }

    private static func freshSession(_ base: String, _ login: DexcomLogin, _ hash: String) async throws -> String {
        let sid = try await DexcomShare.login(base: base, login)
        d.set(sid, forKey: K.sid); d.set(hash, forKey: K.sidHash)
        return sid
    }

    private static func cached(_ hash: String) -> GlucoseLoad? {
        guard d.string(forKey: K.rawHash) == hash, let raw = d.data(forKey: K.raw),
              let rs = GlucoseLogic.parseReadings(raw), !rs.isEmpty else { return nil }
        return .readings(rs, offline: true)
    }
}
