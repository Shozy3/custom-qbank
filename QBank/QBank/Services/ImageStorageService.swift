import Foundation

/// Manages saving and loading question images under Application Support.
struct ImageStorageService {
    private let baseURL: URL

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        baseURL = appSupport.appendingPathComponent("QBank/images", isDirectory: true)
        try? FileManager.default.createDirectory(at: baseURL, withIntermediateDirectories: true)
    }

    /// Save image data with a unique filename. Returns the filename.
    func save(_ data: Data, filename: String? = nil) throws -> String {
        let name = filename ?? "\(UUID().uuidString).png"
        let url = baseURL.appendingPathComponent(name)
        try data.write(to: url)
        return name
    }

    /// Load image data by filename.
    func load(filename: String) -> Data? {
        let url = baseURL.appendingPathComponent(filename)
        return try? Data(contentsOf: url)
    }

    /// Delete an image by filename.
    func delete(filename: String) {
        let url = baseURL.appendingPathComponent(filename)
        try? FileManager.default.removeItem(at: url)
    }

    /// Full URL for an image filename
    func url(for filename: String) -> URL {
        baseURL.appendingPathComponent(filename)
    }
}
