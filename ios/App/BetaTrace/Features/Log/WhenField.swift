import SwiftUI

// STUB (hour-1, §3.7). Owner replaces the body; keep the initialiser exactly.
struct WhenField: View {
    @Binding var date: Date
    init(date: Binding<Date>) { _date = date }
    var body: some View {
        ContentUnavailableView("When", systemImage: "clock", description: Text("Coming in the next build."))
            .background(Color.surfaceBase)
    }
}
