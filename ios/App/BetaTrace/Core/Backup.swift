import Foundation

// §3.6.5. Export = everything needed to rebuild the logs on a fresh install, except Dexcom (credentials, readings: they re-sync) and chat.
// Import accepts a native export or the §3.6.0 Safari legacy dump. Both are insert-only by id; photos never overwrite.
private struct BackupFile: Codable {
    var format = "betatrace-backup"
    var v = 1
    var exportedAt: Date
    var meals: [Meal]
    var doses: [InsulinDose]
    var readings: [GlucoseReading]                 // manual only
    var favourites: [FavouriteMeal]
    var settings: Settings
    var aiProfile: AIProfile
    var photos: [String: String]                   // id → base64 JPEG

    /// Lenient: a bad element is skipped (and counted) rather than failing the whole import.
    struct Lossy<T: Decodable>: Decodable { let value: T?; init(from d: Decoder) throws { value = try? T(from: d) } }
    struct Incoming: Decodable {
        var format: String
        var meals: [Lossy<Meal>]?, doses: [Lossy<InsulinDose>]?, readings: [Lossy<GlucoseReading>]?, favourites: [Lossy<FavouriteMeal>]?
        var settings: Settings?, aiProfile: AIProfile?, photos: [String: String]?
    }
}

extension AppStore {
    /// Temp file "BetaTrace-<yyyy-MM-dd>.betatrace.json".
    func exportBackup() throws -> URL {
        let manual = readings.filter { $0.source == .manual }
        let photoIds = Set(meals.compactMap(\.photoId) + favourites.compactMap(\.photoId))
        let photos = photoIds.reduce(into: [String: String]()) { out, id in
            if let jpeg = PhotoStore.jpeg(id) { out[id] = jpeg.base64EncodedString() }
        }
        let file = BackupFile(exportedAt: .now, meals: meals, doses: doses, readings: manual, favourites: favourites,
                              settings: settings, aiProfile: aiProfile, photos: photos)
        let day = Date.now.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        let url = URL.temporaryDirectory.appending(path: "BetaTrace-\(day).betatrace.json")
        do { try JSONCoding.encoder.encode(file).write(to: url, options: [.atomic, .completeFileProtection]) }
        catch { throw ValidationError(message: "Couldn't create the export file. Check free storage.") }
        return url
    }

    /// Native export OR legacy Safari dump; insert-only.
    func importBackup(_ url: URL) throws -> ImportReport {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { throw ValidationError(message: "Couldn't open that file.") }
        guard let head = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let format = head["format"] as? String else {
            throw ValidationError(message: "This isn't a BetaTrace backup.")
        }

        switch format {
        case "betatrace-backup":
            guard let b = try? JSONCoding.decoder.decode(BackupFile.Incoming.self, from: data) else {
                throw ValidationError(message: "This backup couldn't be read.")
            }
            var warnings: [String] = []
            func values<T>(_ list: [BackupFile.Lossy<T>]?, _ what: String) -> [T] {
                let l = list ?? [], v = l.compactMap(\.value)
                if v.count < l.count { warnings.append("\(l.count - v.count) \(what) couldn't be read") }
                return v
            }
            let legacy = LegacyData(meals: values(b.meals, "meals"), doses: values(b.doses, "doses"),
                                    manualReadings: values(b.readings, "readings").filter { $0.source == .manual },
                                    settings: b.settings, aiProfile: b.aiProfile, favourites: values(b.favourites, "favourites"), warnings: warnings)
            var r = ImportReport()
            r.photos = savePhotos((b.photos ?? [:]).compactMapValues { Data(base64Encoded: $0) })
            let counts = try importLegacy(legacy)
            r.meals = counts.meals; r.doses = counts.doses; r.readings = counts.readings; r.favourites = counts.favourites; r.warnings = counts.warnings
            return r

        case "betatrace-legacy-dump":
            let dump = try LegacyImport.parseDumpFile(data)
            let legacy = LegacyImport.parse(dump.localStorage, widgetUnit: WidgetConfigStore.load()?.unit)
            let photos = savePhotos(dump.photos)
            var r = try importLegacy(legacy)
            r.photos = photos
            if dexcom == nil, let d = legacy.dexcom {
                // No password in a dump (only ciphertext): reuse the widget's Keychain login if it matches, else ask for the password.
                Task { await restoreLegacyDexcom(d, password: nil) }
            }
            return r

        default:
            throw ValidationError(message: "This isn't a BetaTrace backup.")
        }
    }

    /// Returns how many photos were new. Existing files are never overwritten; remote ids ("uid/x.jpg") are skipped.
    private func savePhotos(_ photos: [String: Data]) -> Int {
        photos.reduce(0) { n, p in
            guard PhotoStore.jpeg(p.key) == nil, (try? PhotoStore.save(jpeg: p.value, id: p.key)) != nil else { return n }
            return n + 1
        }
    }
}
