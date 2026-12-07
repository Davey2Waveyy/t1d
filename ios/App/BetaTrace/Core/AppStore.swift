import SwiftUI
import UIKit

// Contract §3.4. The only state every screen reads.
// Persistence: every stored list/value has a didSet that queues a write on one serial chain to FileStore,
// so writes land in order and no write site (undo closures, Dexcom sync, import) can forget to persist.

struct Toast: Identifiable { let id = UUID(); var message: String; var undo: (() -> Void)? = nil }
struct ImportReport: Equatable, Sendable { var meals = 0, doses = 0, readings = 0, favourites = 0, photos = 0; var warnings: [String] = [] }

@MainActor @Observable final class AppStore {
    let directory: URL
    @ObservationIgnored let files: FileStore
    /// Previews and -BTFixtures: nothing touches disk, load() is a no-op, migration is skipped.
    @ObservationIgnored private(set) var isInMemory = false

    init(directory: URL = AppStore.defaultDirectory) {
        self.directory = directory
        files = FileStore(dir: directory)
        hasSeenSafetyNotice = UserDefaults.standard.bool(forKey: Self.safetyKey)
    }

    nonisolated static var defaultDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "BetaTrace", directoryHint: .isDirectory)
    }

    #if DEBUG
    /// In-memory PreviewData fixtures; use in every #Preview and for the -BTFixtures launch argument.
    static func preview(empty: Bool = false) -> AppStore {
        let s = AppStore(directory: URL.temporaryDirectory.appending(path: "BetaTrace-preview-\(UUID().uuidString)"))
        s.isInMemory = true
        s.persistEnabled = false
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
    var meals: [Meal] = [] { didSet { persist(meals, File.meals) } }
    var doses: [InsulinDose] = [] { didSet { persist(doses, File.doses) } }
    var readings: [GlucoseReading] = [] {        // manual + Dexcom, merged, deduped by id
        didSet {
            guard persistEnabled else { return }
            // Two files; only rewrite the one whose subset changed (the Dexcom file is ~3–4 MB).
            let (om, od) = Self.split(oldValue), (nm, nd) = Self.split(readings)
            if om != nm { persist(nm, File.manual) }
            if od != nd { persist(nd, File.dexcom) }
        }
    }
    var favourites: [FavouriteMeal] = [] { didSet { persist(favourites, File.favourites) } }
    var dexcom: DexcomConnection? { didSet { if dexcom != oldValue { persistValue(dexcom, File.dexcomConnection) } } }
    var dexcomSyncing = false
    var settings = Settings() {                  // → persist + WidgetSync.push(settings) debounced 1 s
        didSet {
            guard settings != oldValue, persistEnabled else { return }
            settingsStored = true
            persistValue(settings, File.settings)
            pushWidgetSettings()
        }
    }
    var aiProfile = AIProfile() {                // → clamp + persist
        didSet {
            if aiProfile.clamped() != aiProfile { aiProfile = aiProfile.clamped(); return }
            guard aiProfile != oldValue, persistEnabled else { return }
            aiProfileStored = true
            persistValue(aiProfile, File.aiProfile)
        }
    }
    var chat: [ChatMessage] = [] { didSet { if chat != oldValue { persist(Array(chat.suffix(60)), File.chat) } } }
    var insightsCache: InsightsCache? { didSet { if insightsCache != oldValue { persistValue(insightsCache, File.insights) } } }
    var hasSeenSafetyNotice: Bool { didSet { UserDefaults.standard.set(hasSeenSafetyNotice, forKey: Self.safetyKey) } }
    var toast: Toast?                            // UndoToastOverlay shows it ~5 s, then nil

    // Dexcom internals for Core/DexcomSync.swift.
    @ObservationIgnored var dexcomPassword: String?          // in memory only; never logged or written
    @ObservationIgnored var foregroundSyncTask: Task<Void, Never>?
    @ObservationIgnored private var widgetPushTask: Task<Void, Never>?
    @ObservationIgnored private var persistEnabled = true    // off while load() assigns what it just read
    @ObservationIgnored private var saveChain: Task<Void, Never>?
    @ObservationIgnored private var settingsStored = false   // a settings file exists → legacy/backup import won't override it
    @ObservationIgnored private var aiProfileStored = false

    private static let safetyKey = "hasSeenSafetyNotice"

    enum File {
        static let meals = "meals.json", doses = "doses.json", manual = "readings-manual.json", dexcom = "readings-dexcom.json"
        static let favourites = "favourites.json", settings = "settings.json", aiProfile = "ai-profile.json", chat = "chat.json"
        static let insights = "insights.json", dexcomConnection = "dexcom.json"
    }

    /// Reads files; idempotent (re-reading after pending writes land gives the same state; migration verifies with it).
    func load() async {
        guard !isInMemory else { isLoaded = true; return }
        await flush()
        let f = files
        loadError = nil
        persistEnabled = false
        do {
            meals = try await f.read(File.meals, as: Meal.self).sorted { $0.loggedAt > $1.loggedAt }
            doses = try await f.read(File.doses, as: InsulinDose.self).sorted { $0.loggedAt > $1.loggedAt }
            let manual = try await f.read(File.manual, as: GlucoseReading.self)
            let dex = try await f.read(File.dexcom, as: GlucoseReading.self)
            var seen = Set<String>()
            readings = (manual + dex).filter { seen.insert($0.id).inserted }.sorted { $0.recordedAt > $1.recordedAt }
            favourites = try await f.read(File.favourites, as: FavouriteMeal.self)
            dexcom = try await f.readValue(File.dexcomConnection, as: DexcomConnection.self)
            if let s = try await f.readValue(File.settings, as: Settings.self) { settings = s; settingsStored = true }
            if let p = try await f.readValue(File.aiProfile, as: AIProfile.self) { aiProfile = p; aiProfileStored = true }
            chat = try await f.read(File.chat, as: ChatMessage.self)
            insightsCache = try await f.readValue(File.insights, as: InsightsCache.self)
        } catch {
            loadError = "Some logs couldn't be read. A copy was kept."   // unreadable file (I/O); nothing is overwritten until a change
        }
        persistEnabled = true
        let problems = await f.takeProblems()
        if !problems.isEmpty {
            loadError = "Some logs couldn't be read. A copy was kept."
            // The bad bytes are in quarantine/ now; rewrite each live file from what decoded so the error doesn't repeat every launch.
            let (manual, dex) = Self.split(readings)
            for name in problems {
                switch name {
                case File.meals: persist(meals, name)
                case File.doses: persist(doses, name)
                case File.manual: persist(manual, name)
                case File.dexcom: persist(dex, name)
                case File.favourites: persist(favourites, name)
                case File.chat: persist(chat, name)
                default: break   // single values: the next change rewrites them; defaults are in use meanwhile
                }
            }
        }
        if loadError == nil && directory == Self.defaultDirectory { sweepPhotos() }
        isLoaded = true
    }

    /// Waits until every queued write has landed.
    func flush() async { await saveChain?.value }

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
    /// Photo files are kept while undo is possible; the next launch's sweep removes unreferenced ones.
    func delete(_ ref: EntryRef) {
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

    // MARK: Migration and backup (A; D's DataSection calls the backup ones in Core/Backup.swift)

    /// Insert-only by id; never replaces; returns counts.
    /// Settings / coach profile apply only when none were ever saved natively; chat and insights only when empty.
    /// The Dexcom connection is restored separately (CapacitorMigration step 6, or Backup for a dump file).
    func importLegacy(_ data: LegacyData) throws -> ImportReport {
        var r = ImportReport(warnings: data.warnings)
        r.meals = insertNew(&meals, data.meals) { $0.loggedAt > $1.loggedAt }
        r.doses = insertNew(&doses, data.doses) { $0.loggedAt > $1.loggedAt }
        r.readings = insertNew(&readings, data.manualReadings + data.dexcomReadings) { $0.recordedAt > $1.recordedAt }
        var favs = favourites
        for f in data.favourites where !favs.contains(where: { $0.id == f.id }) { favs.append(f); r.favourites += 1 }
        if r.favourites > 0 { favourites = favs }
        if let s = data.settings, !settingsStored { settings = s; settingsStored = true }
        if let p = data.aiProfile, !aiProfileStored { aiProfile = p; aiProfileStored = true }
        if chat.isEmpty, !data.chat.isEmpty { chat = data.chat }
        if insightsCache == nil, let i = data.insights { insightsCache = i }
        return r
    }

    // MARK: Helpers

    private func key(_ name: String) -> String { name.trimmingCharacters(in: .whitespaces).lowercased() }
    private func fold(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }

    private func upsert<T: Identifiable>(_ list: inout [T], _ item: T, by order: (T, T) -> Bool) where T.ID == String {
        var l = list   // one assignment → one write
        l.removeAll { $0.id == item.id }
        l.append(item)
        l.sort(by: order)
        list = l
    }

    /// Insert-only by id (also dedupes within `items`); never replaces. One assignment → one write.
    private func insertNew<T: Identifiable>(_ list: inout [T], _ items: [T], by order: (T, T) -> Bool) -> Int where T.ID == String {
        var have = Set(list.map(\.id))
        let new = items.filter { have.insert($0.id).inserted }
        guard !new.isEmpty else { return 0 }
        list = (list + new).sorted(by: order)
        return new.count
    }

    private func restore(_ m: Meal) { upsert(&meals, m) { $0.loggedAt > $1.loggedAt } }

    private func setFavourite(_ on: Bool, meal m: Meal) {
        var f = favourites
        f.removeAll { $0.id == key(m.foodName) }
        if on { f.insert(FavouriteMeal(m), at: 0) }
        favourites = f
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

    // MARK: Persistence

    private func persist<T: Encodable & Sendable>(_ items: [T], _ name: String) {
        guard persistEnabled else { return }
        enqueue { try await $0.write(items, name) }
    }

    private func persistValue<T: Encodable & Sendable>(_ value: T?, _ name: String) {
        guard persistEnabled else { return }
        enqueue { try await $0.writeValue(value, name) }
    }

    /// One serial chain: each write waits for the previous one, so an older snapshot can never land after a newer one.
    private func enqueue(_ op: @escaping @Sendable (FileStore) async throws -> Void) {
        let prev = saveChain, f = files
        saveChain = Task { [weak self] in
            await prev?.value
            do { try await op(f) } catch {
                self?.toast = Toast(message: "Couldn't save to this iPhone. Check free storage.")
            }
        }
    }

    private static func split(_ rs: [GlucoseReading]) -> ([GlucoseReading], [GlucoseReading]) {
        (rs.filter { $0.source == .manual }, rs.filter { $0.source == .dexcom })
    }

    /// Photo files no meal or favourite references (deleted meals, cancelled sheets). Runs at load, when no undo can be pending.
    /// ponytail: skipped whenever any file failed to decode, so a quarantined meals.json can't orphan every photo.
    /// Photos named in quarantine/ are kept too: the meal that was dropped there may be recovered later.
    private func sweepPhotos() {
        let used = Set(meals.compactMap(\.photoId) + favourites.compactMap(\.photoId))
        let q = directory.appending(path: "quarantine", directoryHint: .isDirectory)
        let quarantined = ((try? FileManager.default.contentsOfDirectory(at: q, includingPropertiesForKeys: nil)) ?? [])
            .compactMap { try? String(contentsOf: $0, encoding: .utf8) }.joined()
        let names = (try? FileManager.default.contentsOfDirectory(atPath: PhotoStore.directory.path)) ?? []
        for n in names where n.hasSuffix(".jpg") {
            let id = String(n.dropLast(4))
            if !used.contains(id), !quarantined.contains(id) { PhotoStore.delete(id) }
        }
    }
}
