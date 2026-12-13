import Foundation

/// Everything the app saves, in one versioned document.
struct LibrarySnapshot: Codable, Equatable {
    var version: Int = 1
    var clips: [Clip] = []
    var categories: [Category] = []
}

protocol LibraryPersisting {
    func load() throws -> LibrarySnapshot?
    func save(_ snapshot: LibrarySnapshot) throws
}

/// Saves the library as JSON in the app's Application Support directory (on device only).
final class FileLibraryStorage: LibraryPersisting {
    let fileURL: URL

    init(directory: URL) {
        self.fileURL = directory.appendingPathComponent("library.json")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    static func defaultDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Copycat", isDirectory: true)
    }

    static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }

    static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    func load() throws -> LibrarySnapshot? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        let data = try Data(contentsOf: fileURL)
        return try Self.decoder().decode(LibrarySnapshot.self, from: data)
    }

    func save(_ snapshot: LibrarySnapshot) throws {
        let data = try Self.encoder().encode(snapshot)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtection])
    }
}

/// In-memory storage for previews and tests.
final class MemoryLibraryStorage: LibraryPersisting {
    var snapshot: LibrarySnapshot?
    init(snapshot: LibrarySnapshot? = nil) { self.snapshot = snapshot }
    func load() throws -> LibrarySnapshot? { snapshot }
    func save(_ snapshot: LibrarySnapshot) throws { self.snapshot = snapshot }
}
