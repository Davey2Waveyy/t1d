import SwiftUI

/// Home (§4.1): hero, Dexcom problem line, Log again chips, insights, today strip, recent activity.
struct HomeView: View {
    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var chipTick = 0

    init() {}

    private var isEmpty: Bool { store.isLoaded && store.readings.isEmpty && store.meals.isEmpty && store.doses.isEmpty }

    var body: some View {
        ScrollView {
            if isEmpty {
                emptyState.padding(.top, 40)
            } else {
                VStack(alignment: .leading, spacing: 20) {
                    if store.loadError != nil { errorLine }
                    GlucoseHeroCard()
                    dexcomProblem
                    chips
                    InsightsCard()
                    today
                    recent
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
                .redacted(reason: store.isLoaded ? [] : .placeholder)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.surfaceBase)
        .refreshable { await store.syncDexcom() }
        .navigationTitle("Home")
        .navigationSubtitle(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
    }

    private func openSettings() { router.tab = .more; router.morePath = [.settings] }

    private var errorLine: some View {
        Label("Some dashboard data could not load.", systemImage: "exclamationmark.triangle")
            .font(.footnote).foregroundStyle(Color.textSecondary)
    }

    @ViewBuilder private var dexcomProblem: some View {
        if let text = DexcomText.explain(store.dexcom?.lastError) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.glucoseHigh).accessibilityHidden(true)
                Text(text).font(.subheadline).foregroundStyle(Color.textPrimary).frame(maxWidth: .infinity, alignment: .leading)
                Button("Fix", action: openSettings)
                    .buttonStyle(.bordered).accessibilityLabel("Fix Dexcom connection")
            }
            .card()
            .accessibilityElement(children: .contain)
        }
    }

    @ViewBuilder private var chips: some View {
        let shortcuts = store.mealShortcuts()
        if !shortcuts.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader("Log again")
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(shortcuts) { f in
                            let starred = store.isFavourite(f.foodName)
                            ChipButton(f.foodName, subtitle: Fmt.grams(f.carbs), starred: starred) {
                                chipTick += 1
                                var prefill = f
                                prefill.mealType = .forTime(.now)
                                router.sheet = .newMeal(prefill: prefill)
                            }
                            .contextMenu {
                                Button("Log now", systemImage: "bolt.fill") { chipTick += 1; store.logNow(f) }
                                Button("Edit before logging", systemImage: "pencil") {
                                    var prefill = f
                                    prefill.mealType = .forTime(.now)
                                    router.sheet = .newMeal(prefill: prefill)
                                }
                            }
                            .accessibilityLabel("Log \(f.foodName), \(Fmt.oneDecimal(f.carbs)) g carbs\(starred ? ", favourite" : "")")
                            .accessibilityHint("Long press to log now")
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .contentMargins(.horizontal, 16, for: .scrollContent)
                .padding(.horizontal, -16)
                .sensoryFeedback(.selection, trigger: chipTick)
            }
        }
    }

    private var today: some View {
        let now = Date()
        let t = GlucoseStats.todayTotals(meals: store.meals, doses: store.doses, now: now)
        let day = store.readings(since: now.addingTimeInterval(-86400))
        let tir = day.isEmpty ? nil : GlucoseStats.timeInRange(day, low: store.settings.low, high: store.settings.high).inRange
        return VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Today")
            let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                stat("In range", tir.map { "\($0)%" } ?? "—", caption: "24 h", symbol: "target", tint: .glucoseNormal,
                     a11y: tir.map { "In range, last 24 hours, \($0) percent" } ?? "In range, last 24 hours, no glucose data")
                stat("Carbs", Fmt.grams(t.carbs), caption: "since midnight", symbol: "fork.knife", tint: .carbs,
                     a11y: "Carbs today, \(Fmt.oneDecimal(t.carbs)) grams")
                stat("Insulin", Fmt.units(t.units), caption: "since midnight", symbol: "syringe", tint: .insulin,
                     a11y: "Insulin today, \(Fmt.oneDecimal(t.units)) units")
            }
        }
    }

    private func stat(_ title: String, _ value: String, caption: String, symbol: String, tint: Color, a11y: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: symbol).font(.caption).foregroundStyle(tint).lineLimit(1)
            Text(value).font(.title3.weight(.semibold)).monospacedDigit().foregroundStyle(Color.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(caption).font(.caption2).foregroundStyle(Color.textMuted).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.surfaceRaised, in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.borderSubtle))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(a11y)
    }

    @ViewBuilder private var recent: some View {
        let refs = GlucoseStats.recentActivity(meals: store.meals, doses: store.doses, readings: store.readings, limit: 6)
        if !refs.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader("Recent")
                VStack(spacing: 0) {
                    ForEach(Array(refs.enumerated()), id: \.element) { i, ref in
                        if i > 0 { Divider().overlay(Color.borderSubtle).padding(.leading, 56) }
                        Button { router.edit(ref) } label: { EntryRow(ref).padding(.vertical, 6) }
                            .buttonStyle(.plain)
                            .contextMenu { menu(ref) }
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 4)
                .background(Color.surfaceRaised, in: .rect(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.borderSubtle))
            }
        }
    }

    @ViewBuilder private func menu(_ ref: EntryRef) -> some View {
        let dexcom: Bool = { if case .reading(let id) = ref { return store.reading(id)?.source == .dexcom }; return false }()
        Button(dexcom ? "Details" : "Edit", systemImage: dexcom ? "info.circle" : "pencil") { router.edit(ref) }
        if case .reading = ref {} else {
            Button("Log again", systemImage: "arrow.counterclockwise") { router.logAgain(ref, store: store) }
        }
        if !dexcom {
            Button("Delete", systemImage: "trash", role: .destructive) { store.delete(ref) }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No data yet", systemImage: "drop")
        } description: {
            Text("Log a meal, a dose or a reading, or connect Dexcom.")
        } actions: {
            VStack(spacing: 10) {
                Button { router.sheet = .newMeal() } label: { Label("Log meal", systemImage: "fork.knife").frame(maxWidth: 240) }
                    .buttonStyle(.borderedProminent).foregroundStyle(Color.onInk)
                Button { router.sheet = .newInsulin() } label: { Label("Log insulin", systemImage: "syringe").frame(maxWidth: 240) }
                    .buttonStyle(.bordered)
                Button { openSettings() } label: { Label("Connect Dexcom", systemImage: "antenna.radiowaves.left.and.right").frame(maxWidth: 240) }
                    .buttonStyle(.bordered)
            }
            .controlSize(.large)
        }
    }
}

#if DEBUG
#Preview("Data") {
    NavigationStack { HomeView() }
        .environment(AppStore.preview())
        .environment(Router.shared)
        .environment(CoachEngine())
        .tint(.ink)
}

#Preview("Empty") {
    NavigationStack { HomeView() }
        .environment(AppStore.preview(empty: true))
        .environment(Router.shared)
        .environment(CoachEngine())
        .tint(.ink)
}
#endif
