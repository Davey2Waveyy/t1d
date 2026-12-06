import SwiftUI
import UIKit

// Contract §3.4. The only state every screen reads.
// ponytail: skeleton stage — state is in memory only. A wires FileStore (load/persist), Backup and LegacyImport;
// the public API below is frozen, so screens built against it don't change when persistence lands.

struct Toast: Identifiable { let id = UUID(); var message: String; var undo: (() -> Void)? = nil }
struct ImportReport: Equatable, Sendable { var meals = 0, doses = 0, readings = 0, favourites = 0, photos = 0; var warnings: [String] = [] }

@MainActor @Observable final class AppStore {
    let directory: URL

    init(directory: URL = AppStore.defaultDirectory) {
        self.directory = directory
        hasSeenSafetyNotice = UserDefaults.standard.bool(forKey: Self.safetyKey)
    }

    nonisolated static var defaultDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "BetaTrace", directoryHint: .isDirectory)
    }

    #if DEBUG
    /// Temp dir + PreviewData fixtures; use in every #Preview and for the -BTFixtures launch argument.
    static func preview(empty: Bool = false) -> AppStore {
        let s = AppStore(directory: URL.temporaryDirectory.appending(path: "BetaTrace-preview-\(UUID().uuidString)"))
        if !empty {
            let d = PreviewData.make()
            s.meals = d.meals; s.doses = d.doses; s.readings = d.readings; s.favourites = d.favourites
            s.dexcom = d.dexcom; s.settings = d.settings
        }
        s.hasSeenSafetyNotice = true
        s.isLoaded = true
        return s
    }
    #endif

    // MARK: State (all newest first)
    // Setters are internal (not private) only so Core/ extensions in other files (DexcomSync, Backup, LegacyImport) can write.
    // Views must treat these as read-only and go through the write API below.
    var isLoaded = false                         // false → screens render .redacted skeletons
    var loadError: String?                       // e.g. "Some logs couldn't be read. A copy was kept."
    var meals: [Meal] = []
    var doses: [InsulinDose] = []
    var readings: [GlucoseReading] = []          // manual + Dexcom, merged, deduped by id
    var favourites: [FavouriteMeal] = []
    var dexcom: DexcomConnection?
    var dexcomSyncing = false
    var settings = Settings() {                  // → persist + WidgetSync.push(settings) debounced 1 s
        didSet { if settings != oldValue { pushWidgetSettings() } }
    }
    var aiProfile = AIProfile() {                // → clamp + persist
        didSet { if aiProfile.clamped() != aiProfile { aiProfile = aiProfile.clamped() } }
    }
    var chat: [ChatMessage] = []                 // → persist suffix(60)
    var insightsCache: InsightsCache?            // → persist
    var hasSeenSafetyNotice: Bool { didSet { UserDefaults.standard.set(hasSeenSafetyNotice, forKey: Self.safetyKey) } }
    var toast: Toast?                            // UndoToastOverlay shows it ~5 s, then nil

    // Dexcom internals for Core/DexcomSync.swift.
    @ObservationIgnored var dexcomPassword: String?          // in memory only; never logged or written
    @ObservationIgnored var foregroundSyncTask: Task<Void, Never>?
    @ObservationIgnored private var widgetPushTask: Task<Void, Never>?

    private static let safetyKey = "hasSeenSafetyNotice"

    /// Reads files; idempotent.
    func load() async {
        // ponytail: in-memory skeleton; A replaces with FileStore reads (quarantine on decode errors, §3.4).
        isLoaded = true
    }

    // MARK: Writes. Insert-or-replace by id, validate, persist, toast with Undo.

    func save(_ meal: Meal, favourite: Bool? = nil) throws {
        var m = meal
        m.foodName = m.foodName.trimmingCharacters(in: .whitespacesAndNewlines)
        if let e = Validate.mealName(m.foodName) { throw ValidationError(message: e) }
        if !(0...500).contains(m.carbs) { throw ValidationError(message: "Carbs must be between 0 and 500 g.") }
        m.notes = String(m.notes.prefix(500))
        let old = self.meal(m.id)
        let wasFavourite = isFavourite(m.foodName)
        upsert(&meals, m) { $0.loggedAt > $1.loggedAt }
        if let favourite, favourite != wasFavourite { setFavourite(favourite, meal: m) }
        toast = Toast(message: old == nil ? "Meal saved" : "Meal updated") { [weak self] in
            guard let self else { return }
            if let old { upsert(&meals, old) { $0.loggedAt > $1.loggedAt } } else { meals.removeAll { $0.id == m.id } }
            if let favourite, favourite != wasFavourite { setFavourite(wasFavourite, meal: m) }
        }
    }

    func save(_ dose: InsulinDose) throws {
        if let e = Validate.units(String(dose.units)) { throw ValidationError(message: e) }
        var d = dose
        d.brand = String(d.brand.prefix(60)); d.notes = String(d.notes.prefix(500))
        let old = self.dose(d.id)
        upsert(&doses, d) { $0.loggedAt > $1.loggedAt }
        toast = Toast(message: old == nil ? "Dose saved" : "Dose updated") { [weak self] in
            guard let self else { return }
            if let old { upsert(&doses, old) { $0.loggedAt > $1.loggedAt } } else { doses.removeAll { $0.id == d.id } }
        }
    }

    func save(_ reading: GlucoseReading) throws {
        guard reading.source == .manual else { throw ValidationError(message: "Dexcom readings can't be edited.") }
        if !(20...600).contains(reading.mgdl) { throw ValidationError(message: "Readings must be 20–600 mg/dL.") }
        var r = reading
        r.notes = String(r.notes.prefix(500))
        let old = self.reading(r.id)
        upsert(&readings, r) { $0.recordedAt > $1.recordedAt }
        toast = Toast(message: old == nil ? "Reading saved" : "Reading updated") { [weak self] in
            guard let self else { return }
            if let old { upsert(&readings, old) { $0.recordedAt > $1.recordedAt } } else { readings.removeAll { $0.id == r.id } }
        }
    }

    /// Dexcom readings: no-op. Toast "Meal deleted" + Undo.
    func delete(_ ref: EntryRef) {
        // ponytail: photo files are never deleted here (undo may restore the meal); A adds unreferenced-photo cleanup.
        switch ref {
        case .meal(let id):
            guard let m = meal(id) else { return }
            meals.removeAll { $0.id == id }
            toast = Toast(message: "Meal deleted") { [weak self] in self?.restore(m) }
        case .dose(let id):
            guard let d = dose(id) else { return }
            doses.removeAll { $0.id == id }
            toast = Toast(message: "Dose deleted") { [weak self] in
                guard let self else { return }
                upsert(&doses, d) { $0.loggedAt > $1.loggedAt }
            }
        case .reading(let id):
            guard let r = reading(id), r.source == .manual else { return }
            readings.removeAll { $0.id == id }
            toast = Toast(message: "Reading deleted") { [weak self] in
                guard let self else { return }
                upsert(&readings, r) { $0.recordedAt > $1.recordedAt }
            }
        }
    }

    /// loggedAt = now, mealType = .forTime(now); Toast "Logged {name}" + Undo.
    func logNow(_ shortcut: FavouriteMeal) {
        let now = Date()
        let m = Meal(foodName: shortcut.foodName, carbs: shortcut.carbs, protein: shortcut.protein, fat: shortcut.fat, fiber: shortcut.fiber,
                     mealType: .forTime(now), notes: shortcut.notes, photoId: shortcut.photoId, items: shortcut.items, loggedAt: now)
        upsert(&meals, m) { $0.loggedAt > $1.loggedAt }
        toast = Toast(message: "Logged \(m.foodName)") { [weak self] in self?.meals.removeAll { $0.id == m.id } }
    }

    /// Star by lowercased name; snapshot carbs/type/photo/items (notes not stored).
    func toggleFavourite(name: String, from meal: Meal?) {
        let source = meal ?? meals.first { FavouriteMeal($0).id == FavouriteMeal(foodName: name, carbs: 0, mealType: .snack).id }
        guard let source else { favourites.removeAll { $0.id == key(name) }; return }
        setFavourite(!isFavourite(name), meal: source)
    }

    func isFavourite(_ name: String) -> Bool { favourites.contains { $0.id == key(name) } }

    // MARK: Reads

    func meal(_ id: String) -> Meal? { meals.first { $0.id == id } }
    func dose(_ id: String) -> InsulinDose? { doses.first { $0.id == id } }
    func reading(_ id: String) -> GlucoseReading? { readings.first { $0.id == id } }

    /// Oldest first, for charts and stats.
    func readings(since: Date) -> [GlucoseReading] { readings.filter { $0.recordedAt >= since }.reversed() }

    /// Starred first, then distinct recent (getMealShortcuts).
    func mealShortcuts(limit: Int = 6) -> [FavouriteMeal] {
        var seen = Set<String>(), out: [FavouriteMeal] = []
        for f in favourites + meals.map({ FavouriteMeal($0) }) where seen.insert(f.id).inserted {
            out.append(f)
            if out.count == limit { break }
        }
        return out
    }

    /// Distinct past meal names (and favourites) containing query (case/diacritic-insensitive),
    /// ranked: prefix > contains, then favourite, then count, then recency. Empty query → [].
    func nameSuggestions(_ query: String, limit: Int = 5) -> [FavouriteMeal] {
        let q = fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !q.isEmpty else { return [] }
        var byName: [String: (f: FavouriteMeal, count: Int, rank: Int)] = [:]   // rank = recency (lower is newer)
        for (i, m) in meals.enumerated() where fold(m.foodName).contains(q) {
            let k = key(m.foodName)
            if let e = byName[k] { byName[k] = (e.f, e.count + 1, e.rank) } else { byName[k] = (FavouriteMeal(m), 1, i) }
        }
        for f in favourites where fold(f.foodName).contains(q) && byName[f.id] == nil { byName[f.id] = (f, 0, Int.max) }
        return byName.values.sorted { a, b in
            let pa = fold(a.f.foodName).hasPrefix(q), pb = fold(b.f.foodName).hasPrefix(q)
            if pa != pb { return pa }
            let fa = isFavourite(a.f.foodName), fb = isFavourite(b.f.foodName)
            if fa != fb { return fa }
            if a.count != b.count { return a.count > b.count }
            return a.rank < b.rank
        }.prefix(limit).map(\.f)
    }

    /// FoodPortion.foodId → times logged (NutritionMatcher.search boost).
    func foodHistory() -> [String: Int] {
        meals.flatMap { $0.items ?? [] }.reduce(into: [:]) { $0[$1.foodId, default: 0] += 1 }
    }

    /// Distinct non-empty dose brands, most recent first.
    func brands() -> [String] {
        var seen = Set<String>()
        return doses.map { $0.brand.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    // MARK: Photos

    func image(_ photoId: String) -> UIImage? { PhotoStore.image(photoId) }
    func savePhoto(_ image: UIImage) throws -> String { try PhotoStore.save(image) }

    /// C calls on Cancel for photos taken in the sheet.
    func discardPhotoIfUnused(_ photoId: String) {
        guard !meals.contains(where: { $0.photoId == photoId }), !favourites.contains(where: { $0.photoId == photoId }) else { return }
        PhotoStore.delete(photoId)
    }

    // MARK: Migration and backup (A; D's DataSection calls the backup ones)

    /// Insert-only by id; never replaces; returns counts.
    func importLegacy(_ data: LegacyData) throws -> ImportReport {
        var r = ImportReport(warnings: data.warnings)
        r.meals = insertNew(&meals, data.meals) { $0.loggedAt > $1.loggedAt }
        r.doses = insertNew(&doses, data.doses) { $0.loggedAt > $1.loggedAt }
        r.readings = insertNew(&readings, data.manualReadings + data.dexcomReadings) { $0.recordedAt > $1.recordedAt }
        for f in data.favourites where !favourites.contains(where: { $0.id == f.id }) { favourites.append(f); r.favourites += 1 }
        return r
    }

    /// Temp file "BetaTrace-<yyyy-MM-dd>.betatrace.json".
    func exportBackup() throws -> URL {
        // ponytail: skeleton; A implements in Core/Backup.swift (§3.6.5).
        throw ValidationError(message: "Export isn't available yet.")
    }

    /// Native export OR legacy Safari dump; insert-only.
    func importBackup(_ url: URL) throws -> ImportReport {
        // ponytail: skeleton; A implements in Core/Backup.swift (§3.6.5).
        throw ValidationError(message: "Import isn't available yet.")
    }

    // MARK: Helpers

    private func key(_ name: String) -> String { name.trimmingCharacters(in: .whitespaces).lowercased() }
    private func fold(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }

    private func upsert<T: Identifiable>(_ list: inout [T], _ item: T, by order: (T, T) -> Bool) where T.ID == String {
        list.removeAll { $0.id == item.id }
        list.append(item)
        list.sort(by: order)
    }

    private func insertNew<T: Identifiable>(_ list: inout [T], _ items: [T], by order: (T, T) -> Bool) -> Int where T.ID == String {
        let have = Set(list.map(\.id))
        let new = items.filter { !have.contains($0.id) }
        list.append(contentsOf: new)
        list.sort(by: order)
        return new.count
    }

    private func restore(_ m: Meal) { upsert(&meals, m) { $0.loggedAt > $1.loggedAt } }

    private func setFavourite(_ on: Bool, meal m: Meal) {
        favourites.removeAll { $0.id == key(m.foodName) }
        if on { favourites.insert(FavouriteMeal(m), at: 0) }
    }

    private func pushWidgetSettings() {
        widgetPushTask?.cancel()
        let s = settings
        widgetPushTask = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            WidgetSync.push(s)
        }
    }
}
