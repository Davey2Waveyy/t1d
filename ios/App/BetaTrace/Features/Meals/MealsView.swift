import SwiftUI

// STUB (hour-1, §3.7). Owner replaces the body; keep the initialiser exactly.
struct MealsView: View {
    init() {}
    var body: some View {
        ContentUnavailableView("Meals", systemImage: "fork.knife", description: Text("Coming in the next build."))
            .background(Color.surfaceBase)
            .navigationTitle("Meals")
    }
}
