import SwiftUI

// STUB (hour-1, §3.7). Owner replaces the body; keep the initialiser exactly.
struct HomeView: View {
    init() {}
    var body: some View {
        ContentUnavailableView("Home", systemImage: "house", description: Text("Coming in the next build."))
            .background(Color.surfaceBase)
            .navigationTitle("Home")
    }
}
