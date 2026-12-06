import SwiftUI

// STUB (hour-1, §3.7). Owner replaces the body; keep the initialiser exactly.
struct DexcomSection: View {
    init() {}
    var body: some View {
        ContentUnavailableView("Dexcom", systemImage: "sensor", description: Text("Coming in the next build."))
            .background(Color.surfaceBase)
    }
}
