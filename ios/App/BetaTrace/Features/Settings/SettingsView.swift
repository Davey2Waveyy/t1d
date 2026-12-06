import SwiftUI

// STUB (hour-1, §3.7). Owner replaces the body; keep the initialiser exactly.
struct SettingsView: View {
    init() {}
    var body: some View {
        ContentUnavailableView("Settings", systemImage: "gearshape", description: Text("Coming in the next build."))
            .background(Color.surfaceBase)
            .navigationTitle("Settings")
    }
}
