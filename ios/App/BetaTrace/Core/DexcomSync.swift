import Foundation
import WidgetKit

// Contract §3.5. Port of src/lib/dexcomShare.js connect/sync/disconnect, with the same lockout rules as the widget:
// an auth error is never retried automatically; the user reconnects.
extension AppStore {
    private static let keepDays = 90.0

    private static func base(_ region: String) -> String { GlucoseLogic.regionBase[region] ?? GlucoseLogic.regionBase["ous"]! }

    /// Any non-Dexcom failure (offline, timeout, TLS) → DexcomError("Network").
    private static func call<T>(_ op: () async throws -> T) async throws -> T {
        do { return try await op() }
        catch let e as DexcomError { throw e }
        catch { throw DexcomError(code: "Network") }
    }

    /// Login → sessionId → first fetch (1440 min / 288). remember → WidgetConfig.dexcom = login, dexcomSavedAt = now;
    /// else password kept in memory only and WidgetConfig.dexcom = nil. Throws DexcomError(code).
    func connectDexcom(account: String, password: String, region: String, remember: Bool) async throws {
        let name = account.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !password.isEmpty else { throw DexcomError(code: "InvalidArgument") }
        let base = Self.base(region), login = DexcomLogin(accountName: name, password: password, region: region)
        let sid = try await Self.call { try await DexcomShare.login(base: base, login) }
        let raw = try await Self.call { try await DexcomShare.latest(base: base, sessionId: sid, minutes: 1440, maxCount: 288) }
        let now = Date()
        // A new connection replaces whatever was there (incl. a different account's readings).
        if dexcom?.accountName.lowercased() != name.lowercased() { readings.removeAll { $0.source == .dexcom } }
        dexcom = DexcomConnection(accountName: name, region: region, remember: remember, connectedAt: now, lastSyncAt: now, sessionId: sid)
        dexcomPassword = password
        merge(raw, now: now)
        WidgetSync.setDexcom(remember ? login : nil)   // also reloads widget timelines
    }

    /// No-op when disconnected, syncing, or lastError is an auth error (lockout guard; never auto-retry).
    /// Session error → silent re-login with remembered/in-memory password, else lastError = "SessionExpired".
    /// Auth error → lastError = code, WidgetConfig.dexcom = nil. Write-back only if connectedAt unchanged.
    func syncDexcom() async {
        guard let c = dexcom, !dexcomSyncing else { return }
        if let e = c.lastError, GlucoseLogic.isAuthError(e) { return }
        dexcomSyncing = true
        defer { dexcomSyncing = false }
        let base = Self.base(c.region)
        let stillCurrent = { [weak self] in self?.dexcom?.connectedAt == c.connectedAt }
        var sid = c.sessionId
        do {
            var raw: Data?
            if let s = sid {
                do { raw = try await Self.call { try await DexcomShare.latest(base: base, sessionId: s, minutes: 1440, maxCount: 288) } }
                catch let e as DexcomError where GlucoseLogic.isSessionError(e.code) { raw = nil }
            }
            if raw == nil {   // no session or it expired: exactly one fresh login, only with a password we already hold
                guard let password = dexcomPassword ?? (c.remember ? WidgetConfigStore.load()?.dexcom?.password : nil) else {
                    if stillCurrent() { dexcom?.sessionId = nil; dexcom?.lastError = "SessionExpired" }
                    return
                }
                let s = try await Self.call { try await DexcomShare.login(base: base, DexcomLogin(accountName: c.accountName, password: password, region: c.region)) }
                sid = s
                raw = try await Self.call { try await DexcomShare.latest(base: base, sessionId: s, minutes: 1440, maxCount: 288) }
            }
            guard stillCurrent(), let raw else { return }
            let now = Date()
            merge(raw, now: now)
            dexcom?.sessionId = sid; dexcom?.lastSyncAt = now; dexcom?.lastError = nil
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            let code = (error as? DexcomError)?.code ?? "Network"
            guard stillCurrent() else { return }
            dexcom?.lastError = code
            // Dexcom rejected the login: take it away from the widgets too, so they can't retry it into a lockout.
            if GlucoseLogic.isAuthError(code) { dexcomPassword = nil; WidgetSync.setDexcom(nil) }
        }
    }

    /// Clears connection, Dexcom readings, in-memory password, WidgetConfig.dexcom.
    func disconnectDexcom() {
        dexcom = nil
        dexcomPassword = nil
        readings.removeAll { $0.source == .dexcom }
        WidgetSync.setDexcom(nil)
    }

    var dexcomLive: Bool { dexcom != nil && dexcom?.lastError == nil }
    var dexcomPasswordAvailable: Bool { dexcomPassword != nil || WidgetConfigStore.load()?.dexcom != nil }

    /// On .active: sync now, then every 5 min.
    func startForegroundSync() {
        guard !isInMemory else { return }   // previews/-BTFixtures: no network, no "session expired" banner
        foregroundSyncTask?.cancel()
        foregroundSyncTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.syncDexcom()
                try? await Task.sleep(for: .seconds(300))
            }
        }
    }

    func stopForegroundSync() { foregroundSyncTask?.cancel(); foregroundSyncTask = nil }

    /// On launch, ONLY after migration: a remembered connection without a widget login, or no connection → clear the widget login.
    func reconcileWidgetLogin() {
        if dexcom == nil || (dexcom?.remember == true && WidgetConfigStore.load()?.dexcom == nil) { WidgetSync.setDexcom(nil) }
    }

    /// Migration step 6 (§3.6.2) and legacy-dump import. Precedence: (1) the widget's Keychain login → remembered, no network now;
    /// (2) the decrypted WebView password → one connect attempt; (3) neither → account kept, "SessionExpired" asks for the password.
    func restoreLegacyDexcom(_ legacy: LegacyDexcom, password: String?) async {
        if let login = WidgetConfigStore.load()?.dexcom, login.accountName.lowercased() == legacy.account.lowercased() {
            dexcom = DexcomConnection(accountName: login.accountName, region: login.region, remember: true, connectedAt: Date())
            return
        }
        if let password {
            do { try await connectDexcom(account: legacy.account, password: password, region: legacy.region, remember: true); return }
            catch {
                let code = (error as? DexcomError)?.code ?? "Network"
                dexcom = DexcomConnection(accountName: legacy.account, region: legacy.region, remember: false, connectedAt: Date(),
                                          lastError: GlucoseLogic.isAuthError(code) ? code : "SessionExpired")
                return
            }
        }
        dexcom = DexcomConnection(accountName: legacy.account, region: legacy.region, remember: false, connectedAt: Date(), lastError: "SessionExpired")
    }

    /// Merge by id, keep 90 days, newest first.
    private func merge(_ raw: Data, now: Date) {
        let incoming = (GlucoseLogic.parseReadings(raw) ?? []).map { r in
            GlucoseReading(id: "dexcom-\(Int((r.at.timeIntervalSince1970 * 1000).rounded()))", mgdl: r.mgdl, recordedAt: r.at, source: .dexcom, trend: r.trend)
        }
        let cutoff = now.addingTimeInterval(-Self.keepDays * 86400)
        var byId = Dictionary(readings.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for r in incoming { byId[r.id] = r }
        let merged = byId.values.filter { $0.source == .manual || $0.recordedAt >= cutoff }.sorted { $0.recordedAt > $1.recordedAt }
        if merged != readings { readings = merged }
    }
}

enum DexcomText {
    /// Verbatim from src/lib/dexcomShare.js explainDexcomError (verified).
    static func explain(_ code: String?) -> String? {
        guard let code, !code.isEmpty else { return nil }
        let has = { (p: String) in code.range(of: p, options: [.regularExpression, .caseInsensitive]) != nil }
        if has("MaxAttempts|AccountLocked") { return "Too many sign-in attempts. Dexcom paused sign-in for a while; wait 10 minutes, then reconnect." }
        if has("PasswordInvalid|AccountNotFound") { return "Dexcom did not accept that login. Check the username, password, and region (a Canadian account is \"Outside the US\")." }
        if has("SessionExpired") { return "Your Dexcom session expired. Enter your password to reconnect." }
        if has("Network") { return "Could not reach Dexcom. Check your connection." }
        return "Dexcom returned an error (\(code))."
    }
}
