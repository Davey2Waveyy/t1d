import SwiftUI

// STUB (hour-1, §3.7). Owner replaces the body; keep Mode and the initialiser exactly.
struct InsulinLogSheet: View {
    enum Mode: Hashable { case new(prefill: InsulinDose?), edit(InsulinDose) }
    let mode: Mode
    init(mode: Mode) { self.mode = mode }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ContentUnavailableView("Log insulin", systemImage: "syringe", description: Text("Coming in the next build."))
                .navigationTitle("Log insulin")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDragIndicator(.visible)
    }
}
