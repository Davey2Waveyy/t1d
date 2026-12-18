import SwiftUI

/// Glucose tab (§4.2): range picker, chart, Avg/GMI/SD, time in range, recent readings.
struct GlucoseView: View {
    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    @AppStorage("glucoseRangeHours") private var hours = 24

    init() {}

    private static let ranges: [(label: String, hours: Int, a11y: String)] = [
        ("24H", 24, "24 hours"), ("7D", 168, "7 days"), ("30D", 720, "30 days"), ("90D", 2160, "90 days"),
    ]

    var body: some View {
        let inRange = store.readings(since: .now.addingTimeInterval(-Double(hours) * 3600))
        List {
            Section {
                Picker("Range", selection: $hours) {
                    ForEach(Self.ranges, id: \.hours) { Text($0.label).accessibilityLabel($0.a11y).tag($0.hours) }
                }
                .pickerStyle(.segmented)
                .sensoryFeedback(.selection, trigger: hours)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

                if let e = store.loadError, !e.isEmpty {
                    Label("Some glucose data could not load.", systemImage: "exclamationmark.triangle")
                        .font(.footnote).foregroundStyle(Color.textSecondary)
                        .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                }
            }

            if store.isLoaded && inRange.isEmpty {
                Section { empty.listRowBackground(Color.clear) }
            } else {
                Section {
                    GlucoseChart(range: Double(hours) * 3600)
                        .padding(.vertical, 8)
                }
                .listRowBackground(Color.surfaceRaised)
                Section { stats(inRange) }.listRowBackground(Color.surfaceRaised)
                Section { TimeInRangeBar(readings: inRange, settings: store.settings).padding(.vertical, 4) }
                    .listRowBackground(Color.surfaceRaised)
            }

            if !store.readings.isEmpty {
                Section("Recent readings") {
                    ForEach(store.readings.prefix(5)) { r in
                        Button { router.edit(.reading(r.id)) } label: { EntryRow(.reading(r.id)) }
                            .buttonStyle(.plain)
                            .accessibilityHint(r.source == .dexcom ? "Shows details" : "Edits this reading")
                            .swipeActions(edge: .trailing) {
                                if r.source == .manual {
                                    Button("Delete", systemImage: "trash", role: .destructive) { store.delete(.reading(r.id)) }
                                }
                            }
                    }
                }
                .listRowBackground(Color.surfaceRaised)
            }
        }
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(Color.surfaceBase)
        .redacted(reason: store.isLoaded ? [] : .placeholder)
        .refreshable { await store.syncDexcom() }
        .navigationTitle("Glucose")
    }

    private func stats(_ rs: [GlucoseReading]) -> some View {
        let unit = store.settings.unit
        let avg = GlucoseStats.average(rs), sd = GlucoseStats.sd(rs)
        return HStack(spacing: 0) {
            stat("Average", avg.map { unit.string($0) } ?? "—", unit.label, a11y: "Average glucose")
            Divider().overlay(Color.borderSubtle)
            stat("GMI", avg.map { String(format: "%.1f", GlucoseStats.gmi($0)) } ?? "—", "%", a11y: "Glucose management indicator")
            Divider().overlay(Color.borderSubtle)
            stat("SD", sd.map { unit.string($0) } ?? "—", unit.label, a11y: "Standard deviation")
        }
        .padding(.vertical, 4)
    }

    private func stat(_ title: String, _ value: String, _ unit: String, a11y: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption).foregroundStyle(Color.textSecondary)
            Text(value).font(.title3.weight(.semibold)).monospacedDigit().foregroundStyle(Color.textPrimary)
            Text(unit).font(.caption2).foregroundStyle(Color.textMuted)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(a11y), \(value == "—" ? "no data" : "\(value) \(unit == "%" ? "percent" : unit)")")
    }

    private var empty: some View {
        ContentUnavailableView {
            Label("No glucose data in this range", systemImage: "waveform.path.ecg")
        } description: {
            Text(store.dexcom == nil ? "Log a fingerstick reading or connect Dexcom." : "Try a longer range, or log a fingerstick reading.")
        } actions: {
            Button("Log a reading") { router.sheet = .newGlucose }
                .buttonStyle(.borderedProminent).foregroundStyle(Color.onInk)
            if store.dexcom == nil {
                Button("Connect Dexcom") { router.tab = .more; router.morePath = [.settings] }
            }
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack { GlucoseView() }
        .environment(AppStore.preview())
        .environment(Router.shared)
        .tint(.ink)
}
#endif
