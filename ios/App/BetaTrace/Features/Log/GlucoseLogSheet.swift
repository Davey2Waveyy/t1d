import SwiftUI

// STUB (hour-1, §3.7). Owner replaces the body; keep Mode and the initialiser exactly.
struct GlucoseLogSheet: View {
    enum Mode: Hashable { case new, edit(GlucoseReading) }   // dexcom → read-only
    let mode: Mode
    init(mode: Mode) { self.mode = mode }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ContentUnavailableView("Log glucose", systemImage: "drop", description: Text("Coming in the next build."))
                .navigationTitle("Log glucose")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDragIndicator(.visible)
    }
}
