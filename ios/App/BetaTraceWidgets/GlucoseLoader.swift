import Foundation

// Widget-side Dexcom load, cache and lockout guard (moved from DexcomShare.swift).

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
