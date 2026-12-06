import UIKit

/// Home Screen quick actions (Info.plist UIApplicationShortcutItems, userInfo "url").
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        // Cold start: park the URL; RootView drains it once launch (migration, safety notice) is done.
        if let url = QuickActionSceneDelegate.url(options.shortcutItem) { MainActor.assumeIsolated { Router.shared.pendingURL = url } }
        let config = UISceneConfiguration(name: nil, sessionRole: session.role)
        config.delegateClass = QuickActionSceneDelegate.self
        return config
    }
}

final class QuickActionSceneDelegate: NSObject, UIWindowSceneDelegate {
    static func url(_ item: UIApplicationShortcutItem?) -> URL? {
        (item?.userInfo?["url"] as? String).flatMap(URL.init(string:))
    }

    /// Warm start: same path as a deep link; RootView applies the dirty-sheet guard via router.open.
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        guard let url = Self.url(shortcutItem) else { return completionHandler(false) }
        Router.shared.pendingURL = url
        completionHandler(true)
    }
}
