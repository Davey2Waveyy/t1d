import SwiftUI

// STUB (hour-1, §3.7). Owner replaces the body; keep the initialiser exactly.
struct GlucoseChart: View {
    let range: TimeInterval, compact: Bool
    init(range: TimeInterval, compact: Bool = false) { self.range = range; self.compact = compact }
    var body: some View {
        ContentUnavailableView("Chart", systemImage: "chart.xyaxis.line", description: Text("Coming in the next build."))
            .background(Color.surfaceBase)
    }
}
