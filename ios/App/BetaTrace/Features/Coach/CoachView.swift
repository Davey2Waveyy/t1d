import SwiftUI

// STUB (hour-1, §3.7). Owner replaces the body; keep the initialiser exactly.
struct CoachView: View {
    init() {}
    var body: some View {
        ContentUnavailableView("Coach", systemImage: "sparkles", description: Text("Coming in the next build."))
            .background(Color.surfaceBase)
            .navigationTitle("Coach")
    }
}
