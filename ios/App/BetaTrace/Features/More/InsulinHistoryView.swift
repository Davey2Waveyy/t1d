import SwiftUI

// STUB (hour-1, §3.7). Owner replaces the body; keep the initialiser exactly.
struct InsulinHistoryView: View {
    init() {}
    var body: some View {
        ContentUnavailableView("Insulin", systemImage: "syringe", description: Text("Coming in the next build."))
            .background(Color.surfaceBase)
            .navigationTitle("Insulin")
    }
}
