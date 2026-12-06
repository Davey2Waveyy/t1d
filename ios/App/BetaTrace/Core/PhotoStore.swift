import UIKit

/// Meal photos in Application Support/BetaTrace/photos/<id>.jpg, decoded images cached.
enum PhotoStore {
    nonisolated(unsafe) private static let cache = NSCache<NSString, UIImage>()   // NSCache is thread-safe
    static var directory: URL { AppStore.defaultDirectory.appending(path: "photos", directoryHint: .isDirectory) }

    /// Ids containing "/" are legacy remote paths: no local file.
    private static func url(_ id: String) -> URL? { id.isEmpty || id.contains("/") ? nil : directory.appending(path: "\(id).jpg") }

    /// Downscale longest edge 1024, JPEG 0.8 → "photo-<uuid>".
    static func save(_ image: UIImage) throws -> String {
        let scale = min(1, 1024 / max(image.size.width, image.size.height, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        guard let jpeg = small.jpegData(compressionQuality: 0.8) else { throw ValidationError(message: "Couldn't save this photo.") }
        let id = "photo-\(UUID().uuidString.lowercased())"
        try save(jpeg: jpeg, id: id)
        cache.setObject(small, forKey: id as NSString)
        return id
    }

    /// Never overwrites an existing file (migration re-runs).
    static func save(jpeg: Data, id: String) throws {
        guard let u = url(id) else { throw ValidationError(message: "Invalid photo id.") }
        if FileManager.default.fileExists(atPath: u.path) { return }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try jpeg.write(to: u, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func jpeg(_ id: String) -> Data? { url(id).flatMap { try? Data(contentsOf: $0) } }

    static func image(_ id: String) -> UIImage? {
        if let i = cache.object(forKey: id as NSString) { return i }
        guard let i = jpeg(id).flatMap(UIImage.init(data:)) else { return nil }
        cache.setObject(i, forKey: id as NSString)
        return i
    }

    static func delete(_ id: String) {
        cache.removeObject(forKey: id as NSString)
        if let u = url(id) { try? FileManager.default.removeItem(at: u) }
    }
}
