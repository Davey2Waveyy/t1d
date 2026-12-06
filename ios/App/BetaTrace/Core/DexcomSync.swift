import Foundation

// Contract §3.5. ponytail: skeleton — the API is frozen; A implements login, sync, 90-day merge and the lockout rules.
extension AppStore {
    /// Login → sessionId → first fetch (1440 min / 288). Throws DexcomError(code).
    func connectDexcom(account: String, password: String, region: String, remember: Bool) async throws {
        throw DexcomError(code: "Network")
    }

    /// No-op when disconnected, syncing, or lastError is an auth error (never auto-retry).
    func syncDexcom() async {}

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
