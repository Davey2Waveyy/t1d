import SwiftUI

// STUB (hour-1, §3.7). Owner replaces the body; keep the initialiser exactly.
struct DataSection: View {
    init() {}
    var body: some View {
        ContentUnavailableView("Data", systemImage: "externaldrive", description: Text("Coming in the next build."))
            .background(Color.surfaceBase)
    }
}
