import SwiftUI

// STUB (hour-1, §3.7). Owner replaces the body; keep the initialiser exactly.
struct FoodBreakdownEditor: View {
    @Binding var items: [MealItem]
    init(items: Binding<[MealItem]>) { _items = items }
    var body: some View {
        ContentUnavailableView("Breakdown", systemImage: "list.bullet", description: Text("Coming in the next build."))
            .background(Color.surfaceBase)
    }
}
