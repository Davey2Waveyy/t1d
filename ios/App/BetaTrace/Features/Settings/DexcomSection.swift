import SwiftUI

/// Settings › Dexcom (§4.8). A Form Section: status pill, latest value, sync / sign in again / disconnect.
struct DexcomSection: View {
    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    @State private var confirmDisconnect = false

    init() {}

    private enum Status { case live, signedOut, problem, notConnected }

    private var status: Status {
        guard let c = store.dexcom else { return .notConnected }
        guard let e = c.lastError else { return .live }
        return GlucoseLogic.isAuthError(e) || GlucoseLogic.isSessionError(e) || e.contains("SessionExpired") ? .signedOut : .problem
    }

    var body: some View {
        Section {
            HStack {
                Label("Dexcom", systemImage: "sensor").foregroundStyle(Color.textPrimary)
                Spacer()
                switch status {
                case .live: StatusPill("Live", symbol: "checkmark.circle", color: .glucoseNormal)
                case .signedOut: StatusPill("Signed out", symbol: "exclamationmark.triangle", color: .glucoseHigh)
                case .problem: StatusPill("Sync problem", symbol: "exclamationmark.triangle", color: .glucoseHigh)
                case .notConnected: StatusPill("Not connected", symbol: "circle.dashed", color: .textSecondary)
                }
            }

            if let c = store.dexcom {
                connected(c)
            } else {
                Text("Bring in your CGM readings live, every 5 minutes.").font(.subheadline).foregroundStyle(Color.textSecondary)
                Button("Connect Dexcom", systemImage: "link") { router.sheet = .dexcomConnect(reconnect: false) }
            }
        } header: {
            Text("Dexcom")
        }
        .listRowBackground(Color.surfaceRaised)
        .confirmationDialog("Disconnect Dexcom?", isPresented: $confirmDisconnect, titleVisibility: .visible) {
            Button("Disconnect", role: .destructive) { store.disconnectDexcom() }
        } message: {
            Text("Readings from Dexcom will be removed from this iPhone.")
        }
    }

    @ViewBuilder private func connected(_ c: DexcomConnection) -> some View {
        TimelineView(.everyMinute) { ctx in
            VStack(alignment: .leading, spacing: 4) {
                if let r = store.readings.first(where: { $0.source == .dexcom }) {
                    let s = store.settings.status(r.mgdl)
                    HStack(spacing: 6) {
                        Image(systemName: s.state.symbol).foregroundStyle(s.state.color).accessibilityHidden(true)
                        Text("\(store.settings.unit.string(r.mgdl)) \(store.settings.unit.label) \(GlucoseLogic.arrow(r.trend))")
                            .font(.headline).monospacedDigit().foregroundStyle(Color.textPrimary)
                        Text(Fmt.age(r.recordedAt, now: ctx.date)).font(.subheadline).foregroundStyle(Color.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Latest \(store.settings.unit.string(r.mgdl)) \(store.settings.unit.label), \(s.word), \(Fmt.age(r.recordedAt, now: ctx.date))")
                }
                Text("\(c.accountName) · \(c.lastSyncAt.map { "synced \(Fmt.age($0, now: ctx.date))" } ?? "not synced yet")")
                    .font(.footnote).foregroundStyle(Color.textSecondary)
            }
        }

        if let text = DexcomText.explain(c.lastError) {
            Label(text, systemImage: "exclamationmark.triangle")
                .font(.footnote).foregroundStyle(Color.textSecondary)
        }

        if status == .signedOut {
            Button("Sign in again", systemImage: "person.crop.circle.badge.checkmark") { router.sheet = .dexcomConnect(reconnect: true) }
        } else {
            Button {
                Task { await store.syncDexcom() }
            } label: {
                HStack {
                    Label(store.dexcomSyncing ? "Syncing…" : "Sync now", systemImage: "arrow.triangle.2.circlepath")
                    if store.dexcomSyncing { Spacer(); ProgressView() }
                }
            }
            .disabled(store.dexcomSyncing)
        }

        Button("Disconnect", systemImage: "xmark.circle", role: .destructive) { confirmDisconnect = true }
    }
}

/// Status capsule: symbol + word + colour (never colour alone). Shared by the Dexcom and coach settings.
struct StatusPill: View {
    private let text: String, symbol: String, color: Color
    init(_ text: String, symbol: String, color: Color) { self.text = text; self.symbol = symbol; self.color = color }

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(color.opacity(0.14), in: .capsule)
            .accessibilityLabel("Status: \(text)")
    }
}
