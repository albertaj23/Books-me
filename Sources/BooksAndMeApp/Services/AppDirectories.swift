import Foundation

struct AppDirectories: Sendable {
    let rootURL: URL

    var libraryURL: URL {
        rootURL.appendingPathComponent("Library", isDirectory: true)
    }

    var thumbnailsURL: URL {
        rootURL.appendingPathComponent("Thumbnails", isDirectory: true)
    }

    var metadataCacheURL: URL {
        rootURL.appendingPathComponent("MetadataCache", isDirectory: true)
    }

    static func live(fileManager: FileManager = .default) throws -> AppDirectories {
        let appSupportURL = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return AppDirectories(
            rootURL: appSupportURL.appendingPathComponent("BooksAndMe", isDirectory: true)
        )
    }

    static func defaultLive(fileManager: FileManager = .default) -> AppDirectories {
        (try? live(fileManager: fileManager))
            ?? AppDirectories(rootURL: fileManager.temporaryDirectory.appendingPathComponent("BooksAndMe", isDirectory: true))
    }

    func prepare(fileManager: FileManager = .default) throws {
        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true, attributes: nil)
        try fileManager.createDirectory(at: libraryURL, withIntermediateDirectories: true, attributes: nil)
        try fileManager.createDirectory(at: thumbnailsURL, withIntermediateDirectories: true, attributes: nil)
        try fileManager.createDirectory(at: metadataCacheURL, withIntermediateDirectories: true, attributes: nil)
    }

    func storedPDFURL(for originalURL: URL, fileHash: String) -> URL {
        let baseName = originalURL.deletingPathExtension().lastPathComponent.sanitizedFilename
        let filename = "\(baseName)-\(fileHash.prefix(10)).pdf"
        return libraryURL.appendingPathComponent(filename, isDirectory: false)
    }

    func thumbnailURL(for bookID: UUID) -> URL {
        thumbnailsURL.appendingPathComponent("\(bookID.uuidString).png", isDirectory: false)
    }
}

private extension String {
    var sanitizedFilename: String {
        let invalid = CharacterSet(charactersIn: "/:\\?%*|\"<>")
        let cleaned = components(separatedBy: invalid).joined(separator: "-")
        let squashed = cleaned.replacingOccurrences(of: " ", with: "-")
        return squashed.isEmpty ? "Book" : squashed
    }
}
