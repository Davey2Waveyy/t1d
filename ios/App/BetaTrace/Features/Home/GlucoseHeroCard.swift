import SwiftUI

// STUB (hour-1, §3.7). Owner replaces the body; keep the initialiser exactly.
struct GlucoseHeroCard: View {
    init() {}
    var body: some View {
        ContentUnavailableView("Glucose", systemImage: "drop", description: Text("Coming in the next build."))
            .background(Color.surfaceBase)
    }
}
