import Foundation
import Observation

// Contract §3.3.
enum AppTab: Hashable { case home, glucose, meals, more, log }   // log: the "+" tab; opens the Log menu, never selected
enum MorePage: Hashable { case insulin, settings, coach, coachSettings, widgets }

enum SheetRoute: Identifiable, Hashable {
    case newMeal(prefill: FavouriteMeal? = nil, photoFirst: Bool = false)
    case editMeal(id: String)
    case newInsulin(prefill: InsulinDose? = nil)       // prefill: units/type/brand/notes, never the time
    case editInsulin(id: String)
    case newGlucose
    case editGlucose(id: String)                       // Dexcom ids open read-only
    case dexcomConnect(reconnect: Bool)
    var id: String { String(describing: self) }
}

@MainActor @Observable final class Router {
    static let shared = Router()       // ponytail: single-window app; one router
    var tab: AppTab = .home
    var morePath: [MorePage] = []
    var sheet: SheetRoute? { didSet { if sheet == nil { sheetIsDirty = false } } }
    var sheetIsDirty = false           // set by log sheets; reset to false when sheet becomes nil
    var pendingURL: URL?               // set while migration / safety notice is up; drained by RootView

    /// Never replace a sheet holding unsaved input.
    private func present(_ route: SheetRoute?, store: AppStore?) -> Bool {
        if sheet != nil, sheetIsDirty {
            store?.toast = Toast(message: "Finish or discard the current entry first")
            return false
        }
        sheet = route
        return true
    }

    func open(_ link: DeepLink, store: AppStore) {
        switch link {
        case .home:
            if present(nil, store: store) { tab = .home }
        case .meals:
            if present(nil, store: store) { tab = .meals }
        case .settings:
            if present(nil, store: store) { tab = .more; morePath = [.settings] }
        case .insulinLog:
            _ = present(.newInsulin(), store: store)
        case .mealLog(let photo, let repeatLast):
            var prefill: FavouriteMeal?
            if repeatLast, let m = store.meals.first {
                prefill = FavouriteMeal(m, notes: m.notes)
                prefill?.mealType = .forTime(.now)
            }
            _ = present(.newMeal(prefill: prefill, photoFirst: photo), store: store)
        }
    }

    func edit(_ ref: EntryRef) {
        switch ref {
        case .meal(let id): _ = present(.editMeal(id: id), store: nil)
        case .dose(let id): _ = present(.editInsulin(id: id), store: nil)
        case .reading(let id): _ = present(.editGlucose(id: id), store: nil)
        }
    }

    func logAgain(_ ref: EntryRef, store: AppStore) {
        switch ref {
        case .meal(let id):
            guard let m = store.meal(id) else { return }
            var f = FavouriteMeal(m, notes: m.notes)
            f.mealType = .forTime(.now)
            _ = present(.newMeal(prefill: f), store: store)
        case .dose(let id):
            guard var d = store.dose(id) else { return }
            d.id = UUID().uuidString
            _ = present(.newInsulin(prefill: d), store: store)
        case .reading: break
        }
    }
}

extension FavouriteMeal {
    /// Snapshot of a meal as a shortcut. Favourites are stored with notes ""; "Log again" passes the meal's notes.
    init(_ m: Meal, notes: String = "") {
        self.init(foodName: m.foodName, carbs: m.carbs, mealType: m.mealType, photoId: m.photoId, items: m.items,
                  protein: m.protein, fat: m.fat, fiber: m.fiber, notes: notes)
    }
}
