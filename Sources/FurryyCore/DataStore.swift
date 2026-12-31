import Foundation

/// Saves and loads everything as one JSON file in a folder on this Mac.
/// Nothing is sent anywhere.
public struct DataStore: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// ~/Library/Application Support/Furryy, or the folder named by FURRYY_DATA_DIR
    /// (handy for trying things out without touching real data).
    public static var defaultDirectory: URL {
        if let override = ProcessInfo.processInfo.environment["FURRYY_DATA_DIR"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Furryy", isDirectory: true)
    }

    var stateURL: URL { directory.appendingPathComponent("state.json") }
    public var photosDirectory: URL { directory.appendingPathComponent("photos", isDirectory: true) }

    public func photoURL(named name: String) -> URL {
        // Only ever a file directly inside the photos folder.
        photosDirectory.appendingPathComponent((name as NSString).lastPathComponent)
    }

    /// Loads saved data. A missing file gives fresh data. A damaged file is set aside
    /// (never deleted) and fresh data is returned.
    public func load() -> AppData {
        guard let data = try? Data(contentsOf: stateURL) else { return AppData() }
        do {
            return try Self.decoder.decode(AppData.self, from: data)
        } catch {
            let stamp = Int(Date().timeIntervalSince1970)
            let aside = directory.appendingPathComponent("state.damaged-\(stamp).json")
            try? FileManager.default.moveItem(at: stateURL, to: aside)
            return AppData()
        }
    }

    public func save(_ data: AppData) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoded = try Self.encoder.encode(data)
        try encoded.write(to: stateURL, options: .atomic)
    }

    public func savePhoto(_ png: Data, named name: String) throws {
        try FileManager.default.createDirectory(at: photosDirectory, withIntermediateDirectories: true)
        try png.write(to: photoURL(named: name), options: .atomic)
    }

    public func deletePhoto(named name: String) {
        try? FileManager.default.removeItem(at: photoURL(named: name))
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
