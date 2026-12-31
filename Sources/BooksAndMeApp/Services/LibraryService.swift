import AppKit
import CryptoKit
import Foundation
import PDFKit
import SwiftData

enum ImportResult {
    case imported(Book, identification: BookIdentificationOutcome)
    case duplicate(Book)

    var book: Book {
        switch self {
        case .imported(let book, _), .duplicate(let book):
            return book
        }
    }

    var identification: BookIdentificationOutcome {
        switch self {
        case .imported(_, let identification):
            return identification
        case .duplicate:
            return .none
        }
    }
}

enum LibraryServiceError: LocalizedError {
    case sourceFileMissing
    case invalidPDF

    var errorDescription: String? {
        switch self {
        case .sourceFileMissing:
            return "The selected PDF could not be found."
        case .invalidPDF:
            return "The selected file is not a readable PDF."
        }
    }
}

@MainActor
final class LibraryService {
    private let directories: AppDirectories
    private let fileManager: FileManager
    private let thumbnailGenerator: ThumbnailGenerating
    private let metadataProvider: BookMetadataProviding
    private let metadataExtractor: PDFMetadataExtractor

    init(
        directories: AppDirectories = .defaultLive(),
        fileManager: FileManager = .default,
        thumbnailGenerator: ThumbnailGenerating? = nil,
        metadataProvider: BookMetadataProviding? = nil,
        metadataExtractor: PDFMetadataExtractor = PDFMetadataExtractor()
    ) {
        self.directories = directories
        self.fileManager = fileManager
        self.thumbnailGenerator = thumbnailGenerator ?? ThumbnailService(
            directories: directories,
            fileManager: fileManager
        )
        self.metadataProvider = metadataProvider ?? BookMetadataService()
        self.metadataExtractor = metadataExtractor
    }

    func importPDF(from sourceURL: URL, into modelContext: ModelContext) async throws -> ImportResult {
        try directories.prepare(fileManager: fileManager)

        guard fileManager.fileExists(atPath: sourceURL.path) else {
            throw LibraryServiceError.sourceFileMissing
        }

        let scopedAccess = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if scopedAccess {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        guard let pdfDocument = PDFDocument(url: sourceURL), pdfDocument.pageCount > 0 else {
            throw LibraryServiceError.invalidPDF
        }

        let fileHash = try hashForFile(at: sourceURL)
        if let duplicate = try fetchDuplicate(
            fileHash: fileHash,
            sourceFilename: sourceURL.lastPathComponent,
            pageCount: pdfDocument.pageCount,
            in: modelContext
        ) {
            return .duplicate(duplicate)
        }

        let storedURL = directories.storedPDFURL(for: sourceURL, fileHash: fileHash)
        if !fileManager.fileExists(atPath: storedURL.path) {
            try fileManager.copyItem(at: sourceURL, to: storedURL)
        }

        let extractedQuery = metadataExtractor.extractQuery(from: pdfDocument, sourceURL: sourceURL)
        let fallbackTitle = extractedQuery.title ?? sourceURL.deletingPathExtension().lastPathComponent

        let book = Book(
            title: fallbackTitle,
            author: extractedQuery.author,
            isbn: extractedQuery.isbn,
            storedFilePath: storedURL.path,
            originalFilename: sourceURL.lastPathComponent,
            storedFileHash: fileHash,
            pageCount: pdfDocument.pageCount
        )

        let identification = await metadataProvider.identificationOutcome(for: extractedQuery)
        if case .applied(let metadata) = identification {
            book.applyMetadata(metadata)
        }

        modelContext.insert(book)
        try modelContext.save()
        await thumbnailGenerator.generateThumbnail(for: book, modelContext: modelContext)
        return .imported(book, identification: identification)
    }

    func applyMetadata(_ metadata: BookMetadata, to book: Book, in modelContext: ModelContext) async throws {
        book.applyMetadata(metadata)
        try modelContext.save()
        await thumbnailGenerator.generateThumbnail(for: book, modelContext: modelContext)
    }

    func identificationCandidates(for book: Book, useCache: Bool = false) async -> [BookMetadata] {
        await metadataProvider.search(
            for: BookMetadataQuery(title: book.title, author: book.author, isbn: book.isbn),
            useCache: useCache
        )
    }

    func delete(_ book: Book, from modelContext: ModelContext) throws {
        try? fileManager.removeItem(at: book.storedFileURL)
        thumbnailGenerator.removeThumbnail(for: book.id, modelContext: modelContext)

        let bookID = book.id
        let positionsDescriptor = FetchDescriptor<ReadingPosition>(
            predicate: #Predicate<ReadingPosition> { position in
                position.bookID == bookID
            }
        )
        let bookmarksDescriptor = FetchDescriptor<Bookmark>(
            predicate: #Predicate<Bookmark> { bookmark in
                bookmark.bookID == bookID
            }
        )

        let positions = try modelContext.fetch(positionsDescriptor)
        let bookmarks = try modelContext.fetch(bookmarksDescriptor)

        positions.forEach(modelContext.delete)
        bookmarks.forEach(modelContext.delete)
        modelContext.delete(book)
        try modelContext.save()
    }

    func reveal(_ book: Book) {
        NSWorkspace.shared.activateFileViewerSelecting([book.storedFileURL])
    }

    func cachedThumbnailURL(for book: Book, in modelContext: ModelContext) -> URL? {
        thumbnailGenerator.cachedThumbnailURL(for: book, modelContext: modelContext)
    }

    private func fetchDuplicate(
        fileHash: String,
        sourceFilename: String,
        pageCount: Int,
        in modelContext: ModelContext
    ) throws -> Book? {
        let hash = fileHash
        let hashDescriptor = FetchDescriptor<Book>(
            predicate: #Predicate<Book> { book in
                book.storedFileHash == hash
            }
        )
        if let duplicate = try modelContext.fetch(hashDescriptor).first {
            return duplicate
        }

        let filename = sourceFilename
        let pages = pageCount
        let heuristicDescriptor = FetchDescriptor<Book>(
            predicate: #Predicate<Book> { book in
                book.originalFilename == filename && book.pageCount == pages
            }
        )
        return try modelContext.fetch(heuristicDescriptor).first
    }

    private func hashForFile(at url: URL) throws -> String {
        let data = try Data(contentsOf: url)
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
