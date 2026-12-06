import SwiftUI

// STUB (hour-1, §3.7). Owner replaces the body; keep Mode and the initialiser exactly.
struct MealLogSheet: View {
    enum Mode: Hashable { case new(prefill: FavouriteMeal?, photoFirst: Bool), edit(Meal) }
    let mode: Mode
    init(mode: Mode) { self.mode = mode }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ContentUnavailableView("Log meal", systemImage: "fork.knife", description: Text("Coming in the next build."))
                .navigationTitle("Log meal")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDragIndicator(.visible)
    }
}
