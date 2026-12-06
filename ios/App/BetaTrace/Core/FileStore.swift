import Foundation

/// Codable JSON files in Application Support/BetaTrace (D2, §3.4).
/// Lists: {"v":1,"items":[…]}; single values: {"v":1,"value":{…}}. Dates ISO 8601 with fractional seconds.
/// Decode is lossy per element. Any decode problem first copies the file to quarantine/<name>-<ISO>.json
/// (never deleted by the app), so the next write may replace the live file without losing bytes.
/// ponytail: whole-file rewrites (Dexcom file ~3–4 MB every 5 min); move to SwiftData past ~100k rows.
actor FileStore {
    let dir: URL
    /// Files that had a decode problem since the last `takeProblems()`.
    private var problems: [String] = []

    init(dir: URL) { self.dir = dir }

    func read<T: Decodable>(_ name: String, as: T.Type) throws -> [T] {
        guard let data = try contents(name) else { return [] }
        do {
            let env = try JSONCoding.decoder.decode(ListEnvelope<T>.self, from: data)
            let items = env.items.compactMap(\.value)
            if items.count != env.items.count { quarantine(name, data) }
            return items
        } catch {
            quarantine(name, data)
            return []
        }
    }

    func readValue<T: Decodable>(_ name: String, as: T.Type) throws -> T? {
        guard let data = try contents(name) else { return nil }
        do { return try JSONCoding.decoder.decode(ValueEnvelope<T>.self, from: data).value }
        catch { quarantine(name, data); return nil }
    }

    func write<T: Encodable & Sendable>(_ items: [T], _ name: String) throws {
        try put(JSONCoding.encoder.encode(ListOut(items: items)), name)
    }

    /// nil removes the file (e.g. Dexcom disconnected).
    func writeValue<T: Encodable & Sendable>(_ value: T?, _ name: String) throws {
        guard let value else { try? FileManager.default.removeItem(at: dir.appending(path: name)); return }
        try put(JSONCoding.encoder.encode(ValueOut(value: value)), name)
    }

    func exists(_ name: String) -> Bool { FileManager.default.fileExists(atPath: dir.appending(path: name).path) }

    func takeProblems() -> [String] { defer { problems = [] }; return problems }

    // MARK: -

    private func contents(_ name: String) throws -> Data? {
        let url = dir.appending(path: name)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }   // missing = empty, not an error
        return try Data(contentsOf: url)
    }

    private func put(_ data: Data, _ name: String) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try data.write(to: dir.appending(path: name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private func quarantine(_ name: String, _ data: Data) {
        problems.append(name)
        let q = dir.appending(path: "quarantine", directoryHint: .isDirectory)
        let stamp = Date().formatted(.iso8601).replacingOccurrences(of: ":", with: "-")
        let base = (name as NSString).deletingPathExtension
        try? FileManager.default.createDirectory(at: q, withIntermediateDirectories: true)
        try? data.write(to: q.appending(path: "\(base)-\(stamp)-\(UUID().uuidString.prefix(4)).json"), options: .atomic)
    }

    private struct Lossy<T: Decodable>: Decodable {
        let value: T?
        init(from d: Decoder) throws { value = try? T(from: d) }
    }
    private struct ListEnvelope<T: Decodable>: Decodable { var v: Int; var items: [Lossy<T>] }
    private struct ValueEnvelope<T: Decodable>: Decodable { var v: Int; var value: T }
    private struct ListOut<T: Encodable>: Encodable { var v = 1; var items: [T] }
    private struct ValueOut<T: Encodable>: Encodable { var v = 1; var value: T }
}

/// Shared JSON setup for FileStore and Backup: ISO 8601 dates with fractional seconds; decoding accepts either.
enum JSONCoding {
    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .custom { d, enc in
            var c = enc.singleValueContainer()
            try c.encode(Date.ISO8601FormatStyle(includingFractionalSeconds: true).format(d))
        }
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { dec in
            let c = try dec.singleValueContainer()
            let s = try c.decode(String.self)
            guard let date = ISODate.parse(s) else { throw DecodingError.dataCorruptedError(in: c, debugDescription: "Bad date \(s)") }
            return date
        }
        return d
    }()
}
