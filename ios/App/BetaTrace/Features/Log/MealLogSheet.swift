import SwiftUI

/// §4.3, the main typing/UX fix. Name with history + table suggestions, carbs with ± buttons, a live breakdown,
/// photo + estimate. Estimates never auto-fill (D10): the user taps Use / Use estimate, and carbs then reads
/// "Estimated, check before saving" until edited by hand.
struct MealLogSheet: View {
    enum Mode: Hashable { case new(prefill: FavouriteMeal?, photoFirst: Bool), edit(Meal) }
    let mode: Mode
    init(mode: Mode) { self.mode = mode }

    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(CoachEngine.self) private var coach
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    private enum Field { case name, carbs, notes }
    @FocusState private var focus: Field?

    private struct Draft: Equatable {
        var name = "", carbs = "", mealType = MealType.forTime(.now), when = Date.now
        var photoId: String? = nil, notes = "", items: [MealItem] = [], favourite: Bool? = nil   // nil = untouched
    }
    @State private var draft = Draft()
    @State private var initial: Draft?
    /// Carbs follow the breakdown until edited by hand ("Carbs set manually" → Match breakdown re-attaches).
    @State private var carbsFollowBreakdown = false
    /// Stored portions whose food id is gone from the table: kept and shown as "Unknown food", never dropped.
    @State private var unknownPortions: [FoodPortion] = []
    /// Macros of the source meal when there's no breakdown to recompute them from.
    @State private var baseMacros: (protein: Double?, fat: Double?, fiber: Double?) = (nil, nil, nil)
    @State private var textEstimate: MealEstimate?
    @State private var photoEstimate = PhotoEstimate.idle
    @State private var sharedPhotos: Set<String> = []      // from the edited meal or a shortcut: never deleted here
    @State private var sheetPhotos: Set<String> = []       // picked in this sheet: discarded unless saved
    @State private var moreOpen = false
    @State private var touched: Set<Field> = []
    @State private var formError: String?
    @State private var savedTick = 0
    @State private var errorTick = 0
    @State private var tick = 0

    private enum PhotoEstimate: Equatable { case idle, running(String), result(MealEstimate, String), noMatch, failed }

    private var editing: Meal? { if case .edit(let m) = mode { m } else { nil } }
    private var prefill: FavouriteMeal? { if case .new(let p, _) = mode { p } else { nil } }
    private var photoFirst: Bool { if case .new(_, true) = mode { true } else { false } }
    private var trimmedName: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var totals: MealTotals { MealTotals(draft.items) }
    private var isEstimated: Bool { carbsFollowBreakdown && !draft.items.isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                if photoFirst, draft.photoId == nil {
                    Section("Start with a photo") { MealPhotoField(photoId: $draft.photoId, large: true) }
                        .listRowBackground(Color.surfaceRaised)
                }
                nameSection
                shortcutsSection
                carbsSection
                if !draft.items.isEmpty || !unknownPortions.isEmpty { breakdownSection }
                Section("Type") {
                    Picker("Type", selection: $draft.mealType) {
                        ForEach(MealType.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(minHeight: 44)
                }
                .listRowBackground(Color.surfaceRaised)
                Section("When") { WhenField(date: $draft.when) }
                    .listRowBackground(Color.surfaceRaised)
                if !(photoFirst && draft.photoId == nil) { photoSection }
                estimateSection
                moreSection
                if let formError { Section { FieldMessage(formError) }.listRowBackground(Color.surfaceRaised) }
            }
            .logSheetChrome(editing == nil ? "Log meal" : "Edit meal", save: editing == nil ? "Save" : "Update",
                            isDirty: initial.map { $0 != draft } ?? false,
                            canSave: !trimmedName.isEmpty && !draft.carbs.trimmingCharacters(in: .whitespaces).isEmpty,
                            onSave: save, onDiscard: { discardSheetPhotos(keep: nil) })
            .toolbar {
                if let m = editing {
                    ToolbarItem(placement: .primaryAction) {
                        EditEntryMenu(logAgain: { router.logAgain(.meal(m.id), store: store) }) {
                            store.delete(.meal(m.id))
                            discardSheetPhotos(keep: nil)
                            dismiss()
                        }
                    }
                }
            }
            .keyboardBar(next: focus == .name ? { focus = .carbs } : nil) { focus = nil }
            .onSubmit { focus = focus == .name ? .carbs : nil }
            .onChange(of: focus) { old, _ in if let old { touched.insert(old) } }
            .onChange(of: draft.items) { if carbsFollowBreakdown { matchBreakdown() } }
            .onChange(of: draft.photoId) { _, id in photoChanged(id) }
            .task(id: draft.name) {
                // Typed estimate chip after 300 ms idle. ponytail: fromText is sync and table-only (fast); no off-main hop.
                // Clear first, so "Use" can never apply the estimate for text the user has already changed.
                textEstimate = nil
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                textEstimate = trimmedName.isEmpty ? nil : MealEstimator.fromText(trimmedName)
            }
            .sensoryFeedback(.success, trigger: savedTick)
            .sensoryFeedback(.warning, trigger: errorTick)
            .sensoryFeedback(.selection, trigger: tick)
            .onAppear(perform: setUp)
            .task {
                guard editing == nil, !photoFirst else { return }
                try? await Task.sleep(for: .milliseconds(150))
                focus = .name
            }
        }
        .presentationDetents([.large])
    }

    // MARK: Sections

    private var nameSection: some View {
        Section("What did you eat?") {
            TextField("e.g. Oatmeal and berries", text: Binding(get: { draft.name }, set: { draft.name = String($0.prefix(120)) }))
                .textInputAutocapitalization(.sentences)
                // A pending autocorrection commits on blur and overwrote the name a tapped suggestion had just filled ("toa" → "Toa").
                .autocorrectionDisabled()
                .submitLabel(.next)
                .focused($focus, equals: .name)
                .frame(minHeight: 44)
                .accessibilityLabel("What did you eat?")
            if focus == .name, !trimmedName.isEmpty { suggestions }
            if touched.contains(.name), let e = Validate.mealName(draft.name) { FieldMessage(e) }
            if let est = textEstimate, draft.carbs.isEmpty || carbsFollowBreakdown, est.items.merged() != draft.items {
                textEstimateChip(est)
            }
        }
        .listRowBackground(Color.surfaceRaised)
    }

    @ViewBuilder private var suggestions: some View {
        let history = store.nameSuggestions(trimmedName)
        let names = Set(history.map(\.id))
        let table = history.count >= 5 ? [] : NutritionMatcher.shared.search(trimmedName, history: store.foodHistory(), limit: 5)
            .filter { !names.contains($0.name.lowercased()) }.prefix(5 - history.count)
        ForEach(history) { f in
            let fav = store.isFavourite(f.foodName)
            Button { applyShortcut(f) } label: {
                suggestionRow(symbol: fav ? "star.fill" : "clock.arrow.circlepath", symbolColor: fav ? .glucoseHigh : .textMuted,
                              title: f.foodName, detail: nil, carbs: Fmt.grams(f.carbs))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(f.foodName), \(Fmt.oneDecimal(f.carbs)) grams carbs\(fav ? ", favourite" : "")")
        }
        ForEach(Array(table)) { food in
            Button { applyFood(food) } label: {
                suggestionRow(symbol: "book.closed", symbolColor: .textMuted, title: food.name, detail: food.serving,
                              carbs: "≈ \(Fmt.grams(food.carbs))")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(food.name), \(Fmt.oneDecimal(food.carbs)) grams carbs")
            .accessibilityHint("From the nutrition table, per \(food.serving)")
        }
    }

    private func suggestionRow(symbol: String, symbolColor: Color, title: String, detail: String?, carbs: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.subheadline).foregroundStyle(symbolColor).frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(Color.textPrimary).lineLimit(1)
                if let detail { Text(detail).font(.footnote).foregroundStyle(Color.textSecondary).lineLimit(1) }
            }
            Spacer(minLength: 8)
            Text(carbs).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Color.carbs)
        }
        .frame(minHeight: 44)
        .contentShape(.rect)
    }

    private func textEstimateChip(_ est: MealEstimate) -> some View {
        let summary = est.items.map { "\($0.food.name) ×\(MealItem.fmt($0.servings))" }.joined(separator: ", ")
        return HStack(spacing: 10) {
            Image(systemName: "sparkle.magnifyingglass").foregroundStyle(Color.carbs).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("≈ \(Fmt.grams(est.totals.carbs))").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(Color.textPrimary)
                Text(summary).font(.footnote).foregroundStyle(Color.textSecondary).lineLimit(2)
            }
            Spacer(minLength: 8)
            Button("Use") { useEstimate(est) }
                .buttonStyle(.borderedProminent).tint(.ink).foregroundStyle(Color.onInk)
                .accessibilityLabel("Use estimate, about \(Fmt.oneDecimal(est.totals.carbs)) grams carbs: \(summary)")
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private var shortcutsSection: some View {
        let shortcuts = editing == nil && prefill == nil && draft.name.isEmpty ? store.mealShortcuts() : []
        if !shortcuts.isEmpty {
            Section("Recent & favourites") {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(shortcuts) { f in
                            let fav = store.isFavourite(f.foodName)
                            ChipButton(f.foodName, subtitle: Fmt.grams(f.carbs), starred: fav) { applyShortcut(f) }
                                .accessibilityLabel("Log \(f.foodName), \(Fmt.oneDecimal(f.carbs)) g carbs\(fav ? ", favourite" : "")")
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
        }
    }

    private var carbsSection: some View {
        Section("Carbs") {
            let field = HStack(alignment: .firstTextBaseline, spacing: 6) {
                TextField("0", text: Binding(get: { draft.carbs }, set: { draft.carbs = $0; carbsFollowBreakdown = false }))
                    .bigNumberField()
                    .multilineTextAlignment(.center)
                    .focused($focus, equals: .carbs)
                    .accessibilityLabel("Carbs in grams")
                Text("g").font(.title3).foregroundStyle(Color.textSecondary).accessibilityHidden(true)
            }
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(spacing: 8) {
                        field
                        HStack { stepButton(-5); stepButton(-1); stepButton(1); stepButton(5) }
                    }
                } else {
                    HStack(spacing: 6) { stepButton(-5); stepButton(-1); field; stepButton(1); stepButton(5) }
                }
            }
            .frame(minHeight: 44)

            if touched.contains(.carbs), let e = Validate.carbs(draft.carbs) { FieldMessage(e) }
            if isEstimated { FieldMessage("Estimated, check before saving", kind: .caution) }
            if !draft.items.isEmpty, !carbsFollowBreakdown {
                HStack {
                    FieldMessage("Carbs set manually", kind: .info, symbol: "hand.raised")
                    Spacer()
                    Button("Match breakdown") { carbsFollowBreakdown = true; matchBreakdown(); tick += 1 }
                        .buttonStyle(.borderless).font(.footnote.weight(.semibold)).frame(minHeight: 44)
                }
            }
            if !draft.items.isEmpty {
                let t = totals
                Text("Net \(Fmt.grams(t.netCarbs)) · Protein \(Fmt.grams(t.protein)) · Fat \(Fmt.grams(t.fat))")
                    .font(.footnote).monospacedDigit().foregroundStyle(Color.textSecondary)
            }
        }
        .listRowBackground(Color.surfaceRaised)
    }

    private func stepButton(_ d: Double) -> some View {
        Button {
            draft.carbs = LogRules.stepCarbs(draft.carbs, by: d)
            carbsFollowBreakdown = false
            tick += 1
        } label: {
            Text(d > 0 ? "+\(Int(d))" : "−\(Int(-d))")
                .font(.subheadline.weight(.semibold)).monospacedDigit()
                .foregroundStyle(Color.textPrimary)
                .frame(minWidth: 44, minHeight: 44)
                .background(Color.surfaceOverlay, in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(d > 0 ? "Add \(Int(d)) \(d == 1 ? "gram" : "grams")" : "Subtract \(Int(-d)) \(d == -1 ? "gram" : "grams")")
    }

    private var breakdownSection: some View {
        Section("Breakdown") {
            if !draft.items.isEmpty { FoodBreakdownEditor(items: $draft.items) }
            ForEach(unknownPortions, id: \.self) { p in
                HStack {
                    Label("Unknown food", systemImage: "questionmark.circle").foregroundStyle(Color.textSecondary)
                    Spacer()
                    Text("\(MealItem.fmt(p.servings)) × serving · no carbs").font(.footnote).foregroundStyle(Color.textMuted)
                }
                .frame(minHeight: 44)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Unknown food, \(MealItem.fmt(p.servings)) servings, not in the nutrition table")
            }
        }
        .listRowBackground(Color.surfaceRaised)
    }

    private var photoSection: some View {
        Section("Photo") {
            MealPhotoField(photoId: $draft.photoId)
            if let id = draft.photoId, store.image(id) != nil, !estimateBusyOrShown(for: id) {
                Button { runEstimate(id) } label: {
                    Label("Estimate from photo", systemImage: "sparkles").frame(minHeight: 44)
                }
                .buttonStyle(.borderless)
            }
        }
        .listRowBackground(Color.surfaceRaised)
    }

    @ViewBuilder private var estimateSection: some View {
        switch photoEstimate {
        case .idle:
            EmptyView()
        case .running:
            Section("Photo estimate") {
                HStack(spacing: 10) { ProgressView(); Text("Estimating…").foregroundStyle(Color.textSecondary) }
                    .frame(minHeight: 44)
                VStack(alignment: .leading, spacing: 10) {
                    Text("White bread, 2 × 1 slice (28 g)")
                    Text("Peanut butter, 1 × 2 tbsp (32 g)")
                }
                .redacted(reason: .placeholder)
                .accessibilityHidden(true)
            }
            .listRowBackground(Color.surfaceRaised)
        case .result(let est, _):
            Section("Photo estimate") {
                HStack(alignment: .firstTextBaseline) {
                    Text(est.suggestedName).font(.headline).foregroundStyle(Color.textPrimary)
                    Spacer(minLength: 8)
                    if est.lowConfidence {
                        Label("Check portion", systemImage: "exclamationmark.triangle")
                            .font(.caption.weight(.semibold)).foregroundStyle(Color.glucoseHigh)
                    }
                }
                FoodBreakdownEditor(items: estimateItems)
                if !est.unmatched.isEmpty {
                    FieldMessage("Couldn't place: \(est.unmatched.joined(separator: ", ")). Type them in the name field, or enter carbs.", kind: .info)
                }
                HStack(spacing: 10) {
                    Button { useEstimate(est) } label: { Text("Use estimate").frame(maxWidth: .infinity, minHeight: 36) }
                        .buttonStyle(.borderedProminent).tint(.ink).foregroundStyle(Color.onInk)
                    Button { photoEstimate = .idle } label: { Text("Dismiss").frame(minHeight: 36) }
                        .buttonStyle(.bordered)
                }
            }
            .listRowBackground(Color.surfaceRaised)
        case .noMatch, .failed:
            Section("Photo estimate") {
                HStack {
                    FieldMessage(photoEstimate == .noMatch ? "Couldn't recognise food in this photo. Enter it manually."
                                                           : "Couldn't estimate this photo. Enter it manually.", kind: .caution)
                    Spacer()
                    Button("Dismiss") { photoEstimate = .idle }.buttonStyle(.borderless).frame(minHeight: 44)
                }
            }
            .listRowBackground(Color.surfaceRaised)
        }
    }

    private var moreSection: some View {
        Section {
            DisclosureGroup("More", isExpanded: $moreOpen) {
                TextField("Timing, symptoms, activity, or anything worth remembering", text: $draft.notes, axis: .vertical)
                    .lineLimit(3...6)
                    .textInputAutocapitalization(.sentences)
                    .focused($focus, equals: .notes)
                    .onChange(of: draft.notes) { _, n in if n.count > 500 { draft.notes = String(n.prefix(500)) } }
                Toggle(isOn: Binding(get: { draft.favourite ?? store.isFavourite(draft.name) }, set: { draft.favourite = $0 })) {
                    Label("Favourite", systemImage: "star")
                }
                .frame(minHeight: 44)
            }
        }
        .listRowBackground(Color.surfaceRaised)
    }

    // MARK: Actions

    private var estimateItems: Binding<[MealItem]> {
        Binding(get: { if case .result(let e, _) = photoEstimate { e.items } else { [] } },
                set: { if case .result(var e, let id) = photoEstimate { e.items = $0; photoEstimate = .result(e, id) } })
    }

    private func estimateBusyOrShown(for id: String) -> Bool {
        switch photoEstimate {
        case .running(let p), .result(_, let p): p == id
        default: false
        }
    }

    private func setUp() {
        guard initial == nil else { return }
        if let m = editing {
            sharedPhotos.formUnion([m.photoId].compactMap { $0 })
            fill(name: m.foodName, carbs: m.carbs, items: m.items, photoId: m.photoId,
                 macros: (m.protein, m.fat, m.fiber), notes: m.notes)
            draft.mealType = m.mealType
            draft.when = m.loggedAt
            moreOpen = true
        } else if let p = prefill {   // never the original time; type for now
            applyShortcut(p)
            draft.notes = p.notes
            moreOpen = !p.notes.isEmpty || store.isFavourite(p.foodName)
        }
        initial = draft
    }

    /// History suggestion, shortcut chip or prefill: fill everything; Save is then one tap away.
    private func applyShortcut(_ f: FavouriteMeal) {
        if let id = f.photoId { sharedPhotos.insert(id) }
        fill(name: f.foodName, carbs: f.carbs, items: f.items, photoId: f.photoId, macros: (f.protein, f.fat, f.fiber), notes: nil)
        draft.mealType = .forTime(.now)
        draft.favourite = nil
        focus = nil
        tick += 1
    }

    private func fill(name: String, carbs: Double, items: [FoodPortion]?, photoId: String?,
                      macros: (Double?, Double?, Double?), notes: String?) {
        let portions = items ?? []
        let known = portions.compactMap { MealItem($0) }
        unknownPortions = portions.filter { MealItem($0) == nil }
        draft.name = name
        draft.items = known
        draft.carbs = Fmt.oneDecimal(carbs)
        draft.photoId = photoId
        if let notes { draft.notes = notes }
        baseMacros = macros
        // Follows the breakdown only when the saved carbs still equal it (else the user had set them by hand).
        carbsFollowBreakdown = !known.isEmpty && unknownPortions.isEmpty && abs(MealTotals(known).carbs - carbs) < 0.05
    }

    /// Table suggestion: name, food × 1, carbs from the table (estimated); focus carbs so they get checked.
    private func applyFood(_ food: Food) {
        draft.name = food.name
        unknownPortions = []
        baseMacros = (nil, nil, nil)
        draft.items = [MealItem(food: food, servings: 1)]
        carbsFollowBreakdown = true
        matchBreakdown()
        focus = .carbs
        tick += 1
    }

    private func useEstimate(_ est: MealEstimate) {
        unknownPortions = []
        baseMacros = (nil, nil, nil)
        draft.items = est.items.merged()
        carbsFollowBreakdown = true
        matchBreakdown()
        if trimmedName.isEmpty { draft.name = String(est.suggestedName.prefix(120)) }
        photoEstimate = .idle
        tick += 1
    }

    private func matchBreakdown() {
        // Removing every item leaves carbs empty rather than a stale total.
        draft.carbs = draft.items.isEmpty ? "" : Fmt.oneDecimal(totals.carbs)
    }

    private func photoChanged(_ id: String?) {
        if let id, !sharedPhotos.contains(id) { sheetPhotos.insert(id) }
        if case .running(let p) = photoEstimate, p != id { photoEstimate = .idle }
        if case .result(_, let p) = photoEstimate, p != id { photoEstimate = .idle }
        if photoFirst, let id, store.image(id) != nil { runEstimate(id) }   // photo-first: estimate on pick
    }

    private func runEstimate(_ id: String) {
        guard let jpeg = PhotoStore.jpeg(id) else { photoEstimate = .failed; return }
        photoEstimate = .running(id)
        AccessibilityNotification.Announcement("Estimating…").post()
        let note = trimmedName, model = coach.isReady(store.aiProfile)
        Task {
            let result: PhotoEstimate
            do { result = try await MealEstimator.fromPhoto(jpeg, note: note, modelAvailable: model).map { .result($0, id) } ?? .noMatch }
            catch { result = .failed }
            // Ignore a result for a photo that changed (or was dismissed) while this ran.
            guard draft.photoId == id, photoEstimate == .running(id) else { return }
            photoEstimate = result
            AccessibilityNotification.Announcement(result == .noMatch ? "Couldn't recognise food" : result == .failed ? "Couldn't estimate" : "Estimate ready").post()
        }
    }

    /// Photos picked in this sheet and not kept. The store also refuses to delete any photo a meal or favourite uses.
    // ponytail: an edit that replaces a photo leaves the old file (undo may restore it); A's unreferenced-photo cleanup owns that.
    private func discardSheetPhotos(keep: String?) {
        for id in sheetPhotos where id != keep { store.discardPhotoIfUnused(id) }
    }

    private func save() {
        touched.formUnion([.name, .carbs])
        guard Validate.mealName(draft.name) == nil, Validate.carbs(draft.carbs) == nil, let carbs = Validate.number(draft.carbs) else {
            errorTick += 1
            return
        }
        let untouchedNow = editing == nil && draft.when == initial?.when
        var m = editing ?? Meal(foodName: "", carbs: 0, mealType: draft.mealType, loggedAt: .now)
        m.foodName = trimmedName
        m.carbs = carbs
        m.mealType = draft.mealType
        m.notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        m.photoId = draft.photoId
        let portions = draft.items.map(\.portion) + unknownPortions
        m.items = portions.isEmpty ? nil : portions
        if draft.items.isEmpty {
            (m.protein, m.fat, m.fiber) = baseMacros
        } else {
            let t = totals, r1 = { (x: Double) in (x * 10).rounded() / 10 }
            (m.protein, m.fat, m.fiber) = (r1(t.protein), r1(t.fat), r1(t.fiber))
        }
        m.estimated = isEstimated
        m.loggedAt = LogRules.resolveWhen(untouchedNow ? .now : draft.when)
        do {
            try store.save(m, favourite: draft.favourite)
            discardSheetPhotos(keep: m.photoId)
            savedTick += 1
            dismiss()
        } catch {
            formError = (error as? ValidationError)?.message ?? "Couldn't save this meal. Try again."
            errorTick += 1
        }
    }
}
