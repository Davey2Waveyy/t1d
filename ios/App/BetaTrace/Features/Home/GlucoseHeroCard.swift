import SwiftUI

/// Home hero (§4.1): latest value, trend, status, age (or stale notice), then a compact chart with 3H/6H/12H/24H.
struct GlucoseHeroCard: View {
    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("homeRange") private var hours = 24
    @ScaledMetric(relativeTo: .largeTitle) private var heroSize = 56

    init() {}

    var body: some View {
        // Skeleton: a plausible reading on the real layout, redacted by HomeView.
        let latest = store.isLoaded ? store.readings.first : GlucoseReading(mgdl: 112, recordedAt: .now, source: .dexcom, trend: "Flat")
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Glucose").font(.headline).foregroundStyle(Color.textPrimary).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { router.tab = .glucose } label: {
                    HStack(spacing: 2) { Text("Details"); Image(systemName: "chevron.right").imageScale(.small) }
                        .font(.subheadline).frame(minHeight: 44)
                }
                .foregroundStyle(Color.textSecondary)
                .accessibilityLabel("Glucose details")
            }
            .padding(.bottom, -8)

            if let latest {
                TimelineView(.everyMinute) { ctx in reading(latest, now: ctx.date) }
                Picker("Chart range", selection: $hours) {
                    ForEach([3, 6, 12, 24], id: \.self) { Text("\($0)H").accessibilityLabel("\($0) hours").tag($0) }
                }
                .pickerStyle(.segmented)
                .sensoryFeedback(.selection, trigger: hours)
                GlucoseChart(range: Double(hours) * 3600, compact: true)
            } else {
                empty
            }
        }
        .card()
    }

    private func reading(_ r: GlucoseReading, now: Date) -> some View {
        let unit = store.settings.unit
        let status = store.settings.status(r.mgdl)
        let stale = now.timeIntervalSince(r.recordedAt) / 60 > GlucoseLogic.staleMinutes
        let trend: (word: String, arrow: String)? = stale ? nil : r.source == .dexcom
            ? GlucoseStats.trendWord(dexcom: r.trend).map { ($0, GlucoseLogic.arrow(r.trend)) }
            : GlucoseStats.trend(store.readings.prefix(3).map { $0 })
        let age = Fmt.age(r.recordedAt, now: now)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(unit.string(r.mgdl))
                    .font(.system(size: heroSize, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color.textPrimary)
                    .contentTransition(reduceMotion ? .identity : .numericText(value: r.mgdl))
                    .animation(reduceMotion ? nil : .snappy, value: r.mgdl)
                Text(unit.label).font(.subheadline).foregroundStyle(Color.textSecondary)
                if let trend {
                    Text(trend.arrow).font(.title.weight(.semibold)).foregroundStyle(status.state.color)
                }
            }
            HStack(spacing: 8) {
                Label(status.word, systemImage: status.state.symbol)
                    .font(.subheadline.weight(.semibold)).foregroundStyle(status.state.color)
                    .lineLimit(1).fixedSize()
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(status.state.color.opacity(0.14), in: .capsule)
                if let trend { Text(trend.word).font(.subheadline).foregroundStyle(Color.textSecondary) }
                Spacer(minLength: 4)
                if stale {
                    Label("Last reading \(age)", systemImage: "clock").font(.footnote).foregroundStyle(Color.glucoseHigh)
                } else {
                    Text(age).font(.footnote).monospacedDigit().foregroundStyle(Color.textMuted)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(spoken(r, status: status.word, trend: trend?.word, stale: stale, now: now))
    }

    /// "Glucose 6.2 millimoles per litre, in range, steady, 3 minutes ago".
    private func spoken(_ r: GlucoseReading, status: String, trend: String?, stale: Bool, now: Date) -> String {
        let unit = store.settings.unit
        let f = RelativeDateTimeFormatter(); f.unitsStyle = .full
        let ago = r.recordedAt > now.addingTimeInterval(-60) ? "just now" : f.localizedString(for: r.recordedAt, relativeTo: now)
        return ["Glucose \(unit.string(r.mgdl)) \(unit == .mmol ? "millimoles per litre" : "milligrams per decilitre")",
                status.lowercased(), trend?.lowercased(), stale ? "last reading \(ago)" : ago]
            .compactMap { $0 }.joined(separator: ", ")
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("No reading", systemImage: "drop").font(.title3.weight(.semibold)).foregroundStyle(Color.textPrimary)
            Text(store.dexcom == nil ? "Connect Dexcom for live glucose, or log a fingerstick reading." : "Waiting for Dexcom. You can log a fingerstick reading.")
                .font(.subheadline).foregroundStyle(Color.textSecondary)
            HStack(spacing: 10) {
                if store.dexcom == nil {
                    Button("Connect Dexcom") { router.tab = .more; router.morePath = [.settings] }
                        .buttonStyle(.borderedProminent).foregroundStyle(Color.onInk)
                }
                Button("Log a reading") { router.sheet = .newGlucose }.buttonStyle(.bordered)
            }
            .controlSize(.large)
        }
    }
}

#if DEBUG
#Preview {
    GlucoseHeroCard().padding().background(Color.surfaceBase)
        .environment(AppStore.preview())
        .environment(Router.shared)
}
#endif
