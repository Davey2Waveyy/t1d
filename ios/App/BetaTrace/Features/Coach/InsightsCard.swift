import SwiftUI

/// "{name}'s take" on Home (§4.9). Renders nothing unless coach.isReady(profile). Generates once per local day
/// (cached in store.insightsCache), again on Refresh. Hidden on failure unless today's cache exists.
struct InsightsCard: View {
    @Environment(AppStore.self) private var store
    @Environment(CoachEngine.self) private var coach
    @Environment(Router.self) private var router

    @State private var summary: DataSummary.Result?
    @State private var busy = false
    @State private var failed = false
    @State private var autoTried = false

    init() {}

    /// Rebuild the summary when the logged data changes.
    private struct DataKey: Hashable { var loaded: Bool, meals: Int, doses: Int, readings: Int, newest: String?, unit: GlucoseUnit, low: Double, high: Double }
    private var dataKey: DataKey {
        DataKey(loaded: store.isLoaded, meals: store.meals.count, doses: store.doses.count, readings: store.readings.count,
                newest: store.readings.first?.id, unit: store.settings.unit, low: store.settings.low, high: store.settings.high)
    }

    private var name: String { store.aiProfile.name }

    var body: some View {
        if coach.isReady(store.aiProfile) {
            VStack(spacing: 0) { content }   // a stable container so .task runs even while the card hides itself
                .task(id: dataKey) {
                    guard store.isLoaded else { return }
                    summary = await coach.summary(store)
                    await autoGenerate()
                }
        }
    }

    @ViewBuilder private var content: some View {
        let thin = (summary?.glucoseDays ?? 0) < 3
        let today = CoachPrompts.localDate(.now)
        let cache = store.insightsCache
        if summary == nil || (busy && !thin) {
            placeholder
        } else if let summary {
            if thin {
                card(stale: false) {
                    Text("Log a few more days of glucose and \(name) will start spotting patterns.")
                        .font(.body).foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if let cache, !(failed && cache.date != today) {
                card(stale: cache.date == today && cache.hash != CoachPrompts.djb2(summary.text), refresh: true) {
                    points(cache.insights)
                }
            }
        }
    }

    private var placeholder: some View {
        card(stale: false) {
            points(Insights(headline: "Steady days, evenings need a look", points: [
                InsightPoint(text: "You spent most of the last 7 days in range.", kind: .good),
                InsightPoint(text: "Lows around 7pm showed up on a few days.", kind: .watch),
            ]))
        }
        .redacted(reason: .placeholder)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name)'s take, loading")
    }

    private func card(stale: Bool, refresh: Bool = false, @ViewBuilder body: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("\(name)’s take").font(.headline).foregroundStyle(Color.textPrimary)
                    .lineLimit(1).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if stale { Text("New data since this morning").font(.footnote).foregroundStyle(Color.textMuted) }
                if refresh {
                    Button { Task { await generate() } } label: {
                        Image(systemName: "arrow.clockwise").frame(width: 44, height: 44)
                    }
                    .foregroundStyle(Color.textSecondary)
                    .disabled(busy)
                    .accessibilityLabel("Refresh insights")
                    .padding(-10)
                }
            }
            body()
            Button {
                router.tab = .more
                router.morePath = [.coach]
            } label: {
                HStack(spacing: 4) { Text("Ask \(name)"); Image(systemName: "chevron.right").imageScale(.small) }
                    .font(.body.weight(.medium)).frame(minHeight: 44)
            }
            .foregroundStyle(Color.textPrimary)
            .padding(.bottom, -8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func points(_ i: Insights) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(CoachPrompts.sentenceCase(i.headline)).font(.body.weight(.semibold)).foregroundStyle(Color.textPrimary)
            ForEach(Array(i.points.enumerated()), id: \.offset) { _, p in
                let k = Self.kind(p.kind)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: k.symbol).foregroundStyle(k.color)
                    Text(p.text).font(.body).foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(k.prefix) \(p.text)")
            }
        }
    }

    private static func kind(_ k: InsightPoint.Kind) -> (symbol: String, color: Color, prefix: String) {
        switch k {
        case .good: ("checkmark.circle", .glucoseNormal, "Going well:")
        case .watch: ("eye", .glucoseHigh, "Worth watching:")
        case .info: ("info.circle", .textSecondary, "Pattern:")
        }
    }

    private func autoGenerate() async {
        guard let summary, summary.glucoseDays >= 3, !autoTried,
              store.insightsCache?.date != CoachPrompts.localDate(.now) else { return }
        autoTried = true
        await generate()
    }

    private func generate() async {
        guard let summary, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            guard let insights = try await coach.insights(store: store) else { failed = true; return }
            store.insightsCache = InsightsCache(date: CoachPrompts.localDate(.now), hash: CoachPrompts.djb2(summary.text), insights: insights, at: .now)
            failed = false
        } catch {
            failed = true
        }
    }
}

#if DEBUG
#Preview {
    ScrollView { InsightsCard().padding() }
        .background(Color.surfaceBase)
        .environment(AppStore.preview())
        .environment(Router.shared)
        .environment(CoachEngine())
}
#endif
