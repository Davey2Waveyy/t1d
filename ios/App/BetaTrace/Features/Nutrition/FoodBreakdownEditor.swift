import SwiftUI

/// Editable nutrition-table breakdown (§4.11, owner F). Emits rows, so place it inside a `Form`/`List` section:
/// item rows (swipe or context menu to remove), an "Add food" search row with results, and a totals footer.
struct FoodBreakdownEditor: View {
    @Binding var items: [MealItem]
    @Environment(AppStore.self) private var store
    @State private var query = ""
    @FocusState private var searching: Bool

    init(items: Binding<[MealItem]>) { _items = items }

    private var results: [Food] {
        NutritionMatcher.shared.search(query, history: store.foodHistory(), limit: query.isEmpty ? 5 : 6)
    }

    var body: some View {
        ForEach($items) { $item in
            FoodItemRow(item: $item) { remove(item.id) }
        }
        .onDelete { items.remove(atOffsets: $0) }

        addRow
        if searching || !query.isEmpty { resultRows }
        if !items.isEmpty { totalsRow }
    }

    private var addRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus.circle.fill").foregroundStyle(Color.ink).imageScale(.large).accessibilityHidden(true)
            TextField("Add food", text: $query)
                .focused($searching)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit { if !query.isEmpty, let f = results.first { add(f) } }
                .accessibilityHint("Search the food table. Results appear below.")
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.textMuted) }
                    .buttonStyle(.plain).frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel("Clear search")
            }
        }
        .frame(minHeight: 44)
    }

    @ViewBuilder private var resultRows: some View {
        let found = results
        if found.isEmpty {
            Label(query.isEmpty ? "Foods you log show up here." : "No match in the food table. Enter carbs manually.",
                  systemImage: query.isEmpty ? "clock" : "magnifyingglass")
                .font(.footnote).foregroundStyle(Color.textSecondary)
        } else {
            ForEach(found) { f in
                Button { add(f) } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.name).foregroundStyle(Color.textPrimary).lineLimit(1)
                            Text(f.serving).font(.footnote).foregroundStyle(Color.textSecondary).lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        Text("≈ \(Fmt.grams(f.carbs))").font(.subheadline).monospacedDigit().foregroundStyle(Color.carbs)
                    }
                    .frame(minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add \(f.name), \(f.serving), about \(Fmt.oneDecimal(f.carbs)) grams carbs")
            }
        }
    }

    private var totalsRow: some View {
        let t = MealTotals(items)
        return Text("Total \(Fmt.oneDecimal(t.carbs)) g carbs · net \(Fmt.oneDecimal(t.netCarbs)) g · \(Fmt.oneDecimal(t.protein)) g protein · \(Fmt.oneDecimal(t.fat)) g fat")
            .font(.footnote).monospacedDigit().foregroundStyle(Color.textSecondary)
            .accessibilityLabel("Total \(Fmt.oneDecimal(t.carbs)) grams carbs, net \(Fmt.oneDecimal(t.netCarbs)) grams, \(Fmt.oneDecimal(t.protein)) grams protein, \(Fmt.oneDecimal(t.fat)) grams fat")
    }

    private func add(_ f: Food) {
        items = (items + [MealItem(food: f, servings: 1)]).merged()
        query = ""
        searching = false
    }

    private func remove(_ id: String) { items.removeAll { $0.id == id } }
}

private struct FoodItemRow: View {
    @Binding var item: MealItem
    let onRemove: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.food.name).foregroundStyle(Color.textPrimary).lineLimit(2)
                Text(item.portionText).font(.footnote).monospacedDigit().foregroundStyle(Color.textSecondary)
                if item.assumedPortion {
                    Label("Check portion", systemImage: "exclamationmark.triangle")
                        .font(.caption.weight(.medium)).foregroundStyle(Color.glucoseHigh)
                }
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 4) }
            HStack(spacing: 12) {
                Text(Fmt.grams(item.carbs)).font(.body.weight(.semibold)).monospacedDigit().foregroundStyle(Color.carbs)
                Stepper("Servings", onIncrement: { step(MealItem.stepUp) }, onDecrement: { step(MealItem.stepDown) })
                    .labelsHidden()
            }
        }
        .frame(minHeight: 44)
        .sensoryFeedback(.selection, trigger: item.servings)
        .contextMenu {
            Button(role: .destructive, action: onRemove) { Label("Remove", systemImage: "trash") }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(a11yLabel)
        .accessibilityValue("\(MealItem.fmt(item.servings)) \(item.servings == 1 ? "serving" : "servings")")
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: step(MealItem.stepUp)
            case .decrement: step(MealItem.stepDown)
            @unknown default: break
            }
        }
        .accessibilityAction(named: "Remove", onRemove)
    }

    private var a11yLabel: String {
        "\(item.food.name), \(item.food.serving) each, \(Fmt.oneDecimal(item.carbs)) grams carbs" + (item.assumedPortion ? ", check portion" : "")
    }

    private func step(_ f: (Double) -> Double) {
        item.servings = f(item.servings)
        item.assumedPortion = false   // the user has now looked at this portion
    }
}

#if DEBUG
#Preview {
    @Previewable @State var items: [MealItem] = MealEstimator.fromText("2 slices toast with peanut butter and a bowl of kraft dinner")?.items ?? []
    Form { Section("Breakdown") { FoodBreakdownEditor(items: $items) } }
        .scrollContentBackground(.hidden).background(Color.surfaceBase)
        .environment(AppStore.preview())
        .tint(.ink)
}
#endif
