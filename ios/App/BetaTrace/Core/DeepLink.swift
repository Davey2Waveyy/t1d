import Foundation

// Contract §3.2. Pure, LogicCheck-tested.
enum DeepLink: Equatable {
    case home, meals, settings, insulinLog
    case mealLog(photo: Bool, repeatLast: Bool)

    /// betatrace://dashboard[/path][?query], trailing slash tolerated. Other scheme/host → nil.
    /// Any other path under dashboard → home (the web router accepted any dashboard path; never dead-end).
    static func parse(_ url: URL) -> DeepLink? {
        guard url.scheme?.lowercased() == "betatrace", url.host?.lowercased() == "dashboard",
              let c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let path = c.path.split(separator: "/").map { $0.lowercased() }
        let q = { (name: String) in c.queryItems?.first { $0.name == name }?.value }
        switch path {
        case ["meals"]: return .meals
        case ["meals", "log"]: return .mealLog(photo: q("photo") == "1", repeatLast: q("repeat") == "last")
        case ["insulin", "log"]: return .insulinLog
        case ["more", "settings"]: return .settings
        default: return .home
        }
    }
}
