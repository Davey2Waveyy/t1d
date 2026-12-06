import SwiftUI

@main
struct BetaTraceApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store: AppStore = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-BTFixtures") { return AppStore.preview() }
        #endif
        return AppStore()
    }()
    @State private var coach = CoachEngine()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(Router.shared)
                .environment(coach)
        }
    }
}
