import SwiftUI

// STUB (hour-1, §3.7). Renders nothing unless coach.isReady(profile).
struct InsightsCard: View {
    @Environment(AppStore.self) private var store
    @Environment(CoachEngine.self) private var coach
    init() {}
    var body: some View {
        if coach.isReady(store.aiProfile) {
            Text("\(store.aiProfile.name)'s take").font(.headline).frame(maxWidth: .infinity, alignment: .leading).card()
        }
    }
}
