import SwiftUI

@main
struct BetaTraceApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store: AppStore = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-BTFixtures") {
            let s = AppStore.preview()
            // -BTTab glucose|meals|coach|log opens a screen directly (scripts/app-store-screens.sh).
            let r = Router.shared
            switch UserDefaults.standard.string(forKey: "BTTab") {
            case "glucose": r.tab = .glucose
            case "meals": r.tab = .meals
            case "coach": r.tab = .more; r.morePath = [.coach]
            case "log": r.open(.mealLog(photo: false, repeatLast: true), store: s)
            default: break
            }
            return s
        }
        #endif
        return AppStore()
    }()
    @State private var coach = CoachEngine()

    init() { _ = SoftwareKeyboard.shared }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(Router.shared)
                .environment(coach)
        }
    }
}
