import SwiftUI
import Charts

/// Meals tab (§4.6): favourites, full history grouped by day, response line + sparkline, search, jump to date.
struct MealsView: View {
    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    @State private var search = ""
    @State private var pickingDate = false
    @State private var jumpDate = Date.now
    @State private var jumpTarget: Date?

    init() {}

    private var query: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var filtered: [Meal] {
        guard !query.isEmpty else { return store.meals }
        return store.meals.filter { $0.foodName.localizedStandardContains(query) || $0.notes.localizedStandardContains(query) }
    }

    var body: some View {
        let groups = MealFormat.byDay(filtered) { $0.loggedAt }
        ScrollViewReader { proxy in
            List {
                if !store.isLoaded {
                    SkeletonRows().listRowBackground(Color.surfaceRaised)
                } else {
                    if store.loadError != nil { LoadErrorLine("Some meal data could not load.").listRowBackground(Color.clear) }
                    if query.isEmpty, !store.favourites.isEmpty { favouritesSection }
                    ForEach(groups, id: \.day) { group in
                        Section {
                            ForEach(group.items) { MealHistoryRow(meal: $0) }
                        } header: {
                            Text(MealFormat.day(group.day)).accessibilityAddTraits(.isHeader)
                        }
                        .id(group.day)
                        .listRowBackground(Color.surfaceRaised)
                    }
                }
            }
            .overlay { emptyState }
            .onChange(of: jumpTarget) { _, day in
                guard let day else { return }
                withAnimation { proxy.scrollTo(day, anchor: .top) }
                jumpTarget = nil
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.surfaceBase)
        .scrollDismissesKeyboard(.interactively)
        .searchable(text: $search, prompt: "Search meals")
        .navigationTitle("Meals")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { jumpDate = .now; pickingDate = true } label: { Label("Jump to date", systemImage: "calendar") }
                    .disabled(store.meals.isEmpty)
                    .popover(isPresented: $pickingDate) { datePopover(groups) }
            }
        }
    }

    // MARK: Sections

    private var favouritesSection: some View {
        Section("Favourites") {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(store.favourites) { f in
                        ChipButton(f.foodName, subtitle: Fmt.grams(f.carbs), starred: true) {
                            var prefill = f
                            prefill.mealType = .forTime(.now)
                            router.sheet = .newMeal(prefill: prefill)
                        }
                        .accessibilityLabel("Log \(f.foodName), \(Fmt.oneDecimal(f.carbs)) g carbs, favourite")
                        .contextMenu {
                            Button("Log now", systemImage: "bolt") { store.logNow(f) }
                            Button("Remove from favourites", systemImage: "star.slash") { store.toggleFavourite(name: f.foodName, from: nil) }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder private var emptyState: some View {
        if store.isLoaded {
            if store.meals.isEmpty {
                ContentUnavailableView {
                    Label("No meals logged", systemImage: "fork.knife")
                } description: {
                    Text("Track what you eat to see how it affects your glucose.")
                } actions: {
                    Button("Log a meal") { router.sheet = .newMeal() }.buttonStyle(.borderedProminent).foregroundStyle(Color.onInk)
                }
            } else if filtered.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
    }

    private func datePopover(_ groups: [(day: Date, items: [Meal])]) -> some View {
        let oldest = store.meals.last?.loggedAt ?? .now
        return DatePicker("Jump to", selection: $jumpDate, in: Calendar.current.startOfDay(for: oldest)...Date.now, displayedComponents: .date)
            .datePickerStyle(.graphical)
            .labelsHidden()
            .padding()
            .frame(minWidth: 320)
            .presentationCompactAdaptation(.popover)
            .onChange(of: jumpDate) { _, picked in
                // Nearest day on or before the pick that has meals; else the oldest day.
                let day = Calendar.current.startOfDay(for: picked)
                jumpTarget = (groups.first { $0.day <= day } ?? groups.last)?.day
                pickingDate = false
            }
    }
}

/// One meal: EntryRow + favourite star, then the 2 h response line and sparkline.
private struct MealHistoryRow: View {
    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    let meal: Meal

    var body: some View {
        let favourite = store.isFavourite(meal.foodName)
        // ponytail: linear scan of readings per visible row (List is lazy); index by time if 90D history makes scrolling hitch.
        let window = store.readings.filter { $0.recordedAt >= meal.loggedAt.addingTimeInterval(-600) && $0.recordedAt <= meal.loggedAt.addingTimeInterval(7200) }
        let minutes = Int(Date.now.timeIntervalSince(meal.loggedAt) / 60)
        let response = MealFormat.response(MealResponse.compute(mealAt: meal.loggedAt, readings: window), unit: store.settings.unit, minutesSinceMeal: minutes)

        Button { router.edit(.meal(meal.id)) } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    EntryRow(.meal(meal.id))
                    if favourite {
                        Image(systemName: "star.fill").imageScale(.small).foregroundStyle(Color.glucoseHigh)
                            .accessibilityLabel("favourite")
                    }
                }
                if response != nil || window.count >= 3 {
                    HStack(spacing: 12) {
                        if let response {
                            Text(response).font(.footnote).monospacedDigit().foregroundStyle(Color.textSecondary)
                        }
                        Spacer(minLength: 0)
                        if window.count >= 3 { Sparkline(readings: window.reversed(), mealAt: meal.loggedAt, unit: store.settings.unit) }
                    }
                    .padding(.leading, 56)   // aligns under the title, past the 44 pt thumbnail
                }
            }
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .entryActions(.meal(meal.id), favouriteName: meal.foodName)
    }
}

/// 0–2 h glucose after a meal; decoration only (the response line carries the meaning).
private struct Sparkline: View {
    let readings: [GlucoseReading]   // oldest first
    let mealAt: Date
    let unit: GlucoseUnit

    var body: some View {
        Chart(readings) { r in
            LineMark(x: .value("Time", r.recordedAt), y: .value("Glucose", unit.fromMgdl(r.mgdl)))
                .interpolationMethod(.monotone)
                .foregroundStyle(Color.ink)
                .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round))
        }
        .chartXScale(domain: mealAt.addingTimeInterval(-600)...mealAt.addingTimeInterval(7200))
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .frame(width: 88, height: 28)
        .accessibilityHidden(true)
    }
}

// MARK: Shared by Meals and Insulin history (owner D)

extension View {
    /// §1.6: trailing Delete; leading Log again (+ Favourite for meals); context menu Edit / Log again / Favourite / Delete.
    func entryActions(_ ref: EntryRef, favouriteName: String? = nil) -> some View { modifier(EntryActions(ref: ref, favouriteName: favouriteName)) }
}

private struct EntryActions: ViewModifier {
    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    let ref: EntryRef
    let favouriteName: String?

    func body(content: Content) -> some View {
        let starred = favouriteName.map(store.isFavourite) ?? false
        content
            .swipeActions(edge: .trailing) {
                Button("Delete", systemImage: "trash", role: .destructive) { store.delete(ref) }
            }
            .swipeActions(edge: .leading) {
                Button("Log again", systemImage: "arrow.counterclockwise") { router.logAgain(ref, store: store) }.tint(.carbs)
                if favouriteName != nil {
                    Button(starred ? "Unfavourite" : "Favourite", systemImage: starred ? "star.slash" : "star") { toggleStar() }.tint(.glucoseHigh)
                }
            }
            .contextMenu {
                Button("Edit", systemImage: "pencil") { router.edit(ref) }
                Button("Log again", systemImage: "arrow.counterclockwise") { router.logAgain(ref, store: store) }
                if favouriteName != nil {
                    Button(starred ? "Unfavourite" : "Favourite", systemImage: starred ? "star.slash" : "star") { toggleStar() }
                }
                Button("Delete", systemImage: "trash", role: .destructive) { store.delete(ref) }
            }
            .sensoryFeedback(.selection, trigger: starred)
    }

    private func toggleStar() {
        guard let name = favouriteName, case .meal(let id) = ref else { return }
        store.toggleFavourite(name: name, from: store.meal(id))
    }
}

/// Footnote error line: icon + text, never colour alone.
struct LoadErrorLine: View {
    private let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle")
            .font(.footnote).foregroundStyle(Color.textSecondary)
    }
}

/// Loading skeleton: the row layout, redacted, so nothing shifts when data arrives.
struct SkeletonRows: View {
    var count = 6
    var body: some View {
        ForEach(0..<count, id: \.self) { _ in
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 10).fill(Color.surfaceOverlay).frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Placeholder meal name").font(.body)
                    Text("Breakfast").font(.footnote)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("00 g").font(.body.weight(.semibold))
                    Text("0:00 AM").font(.footnote)
                }
            }
            .frame(minHeight: 44)
            .redacted(reason: .placeholder)
            .accessibilityHidden(true)
        }
    }
}

#if DEBUG
#Preview("Meals") {
    NavigationStack { MealsView() }
        .environment(AppStore.preview())
        .environment(Router.shared)
        .environment(CoachEngine())
}
#Preview("Meals empty") {
    NavigationStack { MealsView() }
        .environment(AppStore.preview(empty: true))
        .environment(Router.shared)
}
#endif
