import UIKit
import Capacitor

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }

        window = UIWindow(windowScene: windowScene)
        window?.backgroundColor = UIColor(red: 0x0F / 255, green: 0x10 / 255, blue: 0x11 / 255, alpha: 1)
        window?.rootViewController = BridgeViewController()
        window?.makeKeyAndVisible()

        SceneDelegateProxy.shared.scene(scene, willConnectTo: session, options: connectionOptions)

        // Cold launch from a Home Screen quick action: plugins aren't loaded yet, so forward once the web view appears.
        if let item = connectionOptions.shortcutItem, let url = QuickActions.url(for: item) {
            Task { @MainActor in
                for await _ in NotificationCenter.default.notifications(named: .capacitorViewDidAppear) {
                    QuickActions.open(url)
                    break
                }
            }
        }
    }

    // Warm launch from a quick action.
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        guard let url = QuickActions.url(for: shortcutItem) else { return completionHandler(false) }
        QuickActions.open(url)
        completionHandler(true)
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        SceneDelegateProxy.shared.scene(scene, openURLContexts: URLContexts)
    }

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        SceneDelegateProxy.shared.scene(scene, continue: userActivity)
    }
}

/// Home Screen quick actions (Info.plist UIApplicationShortcutItems) -> betatrace:// deep links,
/// delivered to JS as @capacitor/app `appUrlOpen` (retained until a listener consumes it).
enum QuickActions {
    static func url(for item: UIApplicationShortcutItem) -> URL? {
        guard let link = item.userInfo?["url"] as? String, link.hasPrefix("betatrace://dashboard") else { return nil }
        return URL(string: link)
    }

    static func open(_ url: URL) {
        _ = ApplicationDelegateProxy.shared.application(UIApplication.shared, open: url, options: [:])
    }
}
