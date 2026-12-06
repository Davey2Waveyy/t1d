import SwiftUI

// STUB (hour-1, §3.7). Owner replaces the body; keep the initialiser exactly.
struct DexcomConnectSheet: View {
    let reconnect: Bool
    init(reconnect: Bool) { self.reconnect = reconnect }
    var body: some View {
        ContentUnavailableView("Connect Dexcom", systemImage: "sensor", description: Text("Coming in the next build."))
            .background(Color.surfaceBase)
    }
}
