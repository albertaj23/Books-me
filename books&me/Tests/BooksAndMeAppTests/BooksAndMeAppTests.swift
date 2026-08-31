import AppKit
import PDFKit
import SwiftData
import XCTest
@testable import BooksAndMeApp

@MainActor
final class BooksAndMeAppTests: XCTestCase {
    func testImportCopiesPDFAndCreatesABookRecord() async throws {
        let harness = try TestHarness()
        let sourceURL = try harness.makePDF(
            filename: "Dune.pdf",
            title: "Dune",
            author: "Frank Herbert",
            pageCount: 2
        )

        let result = try await harness.libraryService.importPDF(from: sourceURL, into: harness.modelContext)

        guard case .imported(let book, _) = result else {
            return XCTFail("Expected a new import result.")
        }

        XCTAssertEqual(book.title, "Dune")
        XCTAssertEqual(book.author, "Frank Herbert")
        XCTAssertEqual(book.pageCount, 2)
        XCTAssertTrue(harness.fileManager.fileExists(atPath: book.storedFileURL.path))

        let fetchedBooks = try harness.modelContext.fetch(FetchDescriptor<Book>())
        XCTAssertEqual(fetchedBooks.count, 1)
    }

    func testImportAppliesIdentifiedMetadataToBook() async throws {
        let metadata = BookMetadata(
            title: "The Hobbit",
            workTitle: "The Hobbit",
            author: "J.R.R. Tolkien",
            isbn: "9780547928227",
            publisher: "Mariner Books",
            publicationYear: 2012,
            editionLabel: "2012 · Mariner Books",
            coverURL: URL(string: "https://covers.openlibrary.org/b/isbn/9780547928227-L.jpg?default=false"),
            source: .openLibrary,
            openLibraryEditionID: "OL26331930M",
            openLibraryWorkID: "OL27482W",
            googleBooksVolumeID: nil
        )
        let harness = try TestHarness(metadataProvider: StubMetadataProvider(metadata: metadata))
        let sourceURL = try harness.makePDF(
            filename: "The_Hobbit.pdf",
            title: "The Hobbit",
            author: "Unknown",
            pageCount: 2
        )

        let result = try await harness.libraryService.importPDF(from: sourceURL, into: harness.modelContext)

        guard case .imported(let book, _) = result else {
            return XCTFail("Expected a new import result.")
        }

        XCTAssertEqual(book.title, "The Hobbit")
        XCTAssertEqual(book.author, "J.R.R. Tolkien")
        XCTAssertEqual(book.isbn, "9780547928227")
        XCTAssertEqual(book.publisher, "Mariner Books")
        XCTAssertEqual(book.publicationYear, 2012)
        XCTAssertEqual(book.metadataSource, .openLibrary)
        XCTAssertEqual(book.openLibraryEditionID, "OL26331930M")
        XCTAssertEqual(book.openLibraryWorkID, "OL27482W")
        XCTAssertEqual(book.workTitle, "The Hobbit")
        XCTAssertEqual(book.editionLabel, "2012 · Mariner Books")
        XCTAssertEqual(book.coverSourceURL, "https://covers.openlibrary.org/b/isbn/9780547928227-L.jpg?default=false")
    }

    func testImportLeavesAmbiguousEditionsForTheUserToChoose() async throws {
        let candidates = [
            BookMetadata(
                title: "The Hobbit",
                workTitle: "The Hobbit",
                author: "J.R.R. Tolkien",
                isbn: "9780547928227",
                publisher: "Mariner Books",
                publicationYear: 2012,
                editionLabel: "2012 · Mariner Books",
                coverURL: URL(string: "https://covers.openlibrary.org/b/isbn/9780547928227-L.jpg"),
                source: .openLibrary,
                openLibraryEditionID: "OL26331930M",
                openLibraryWorkID: "OL27482W",
                googleBooksVolumeID: nil
            ),
            BookMetadata(
                title: "The Hobbit",
                workTitle: "The Hobbit",
                author: "J.R.R. Tolkien",
                isbn: "9780007440832",
                publisher: "HarperCollins",
                publicationYear: 2011,
                editionLabel: "2011 · HarperCollins",
                coverURL: URL(string: "https://covers.openlibrary.org/b/isbn/9780007440832-L.jpg"),
                source: .openLibrary,
                openLibraryEditionID: "OL24923057M",
                openLibraryWorkID: "OL27482W",
                googleBooksVolumeID: nil
            )
        ]
        let harness = try TestHarness(metadataProvider: StubMetadataProvider(results: candidates))
        let sourceURL = try harness.makePDF(
            filename: "The_Hobbit.pdf",
            title: "The Hobbit",
            author: "J.R.R. Tolkien",
            pageCount: 2
        )

        let result = try await harness.libraryService.importPDF(from: sourceURL, into: harness.modelContext)

        guard case .imported(let book, let identification) = result else {
            return XCTFail("Expected a new import result.")
        }

        XCTAssertEqual(book.title, "The Hobbit")
        XCTAssertNil(book.isbn)
        XCTAssertEqual(book.publisher, nil)
        XCTAssertEqual(identification, .needsSelection(candidates))
    }

    func testZoomScaleIsClampedToPdfBounds() {
        XCTAssertEqual(ReaderCoordinator.clampedZoomScale(0.2), 0.5)
        XCTAssertEqual(ReaderCoordinator.clampedZoomScale(3.0), 3.0, accuracy: 0.0001)
        XCTAssertEqual(ReaderCoordinator.clampedZoomScale(12.0), 5.0)
    }

    func testPDFExtractorFindsAValidISBNInPageText() {
        let extractor = PDFMetadataExtractor()
        XCTAssertEqual(
            extractor.firstISBN(in: "Copyright page\nISBN 978-0-306-40615-7\nPrinted in the USA"),
            "9780306406157"
        )
        XCTAssertNil(extractor.firstISBN(in: "No identifiers here"))
    }

    func testMetadataCacheRoundTripsSearchResults() throws {
        let cacheURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let cache = BookMetadataCache(directoryURL: cacheURL, timeToLive: 60)
        let query = BookMetadataQuery(title: "Dune", author: "Frank Herbert", isbn: nil)
        let metadata = BookMetadata(
            title: "Dune",
            workTitle: "Dune",
            author: "Frank Herbert",
            isbn: "9780441172719",
            publisher: "Ace",
            publicationYear: 1990,
            editionLabel: "1990 · Ace",
            coverURL: URL(string: "https://covers.openlibrary.org/b/isbn/9780441172719-L.jpg"),
            source: .openLibrary,
            openLibraryEditionID: "OL123M",
            openLibraryWorkID: "OL893415W",
            googleBooksVolumeID: nil
        )

        XCTAssertNil(cache.results(for: query))
        cache.store([metadata], for: query)
        XCTAssertEqual(cache.results(for: query), [metadata])
    }

    func testImportingSamePDFReturnsDuplicate() async throws {
        let harness = try TestHarness()
        let sourceURL = try harness.makePDF(
            filename: "Foundation.pdf",
            title: "Foundation",
            author: "Isaac Asimov",
            pageCount: 3
        )

        let firstResult = try await harness.libraryService.importPDF(from: sourceURL, into: harness.modelContext)
        let secondResult = try await harness.libraryService.importPDF(from: sourceURL, into: harness.modelContext)

        guard case .imported(let originalBook, _) = firstResult else {
            return XCTFail("Expected the first import to create a book.")
        }
        guard case .duplicate(let duplicateBook) = secondResult else {
            return XCTFail("Expected the second import to return the existing book.")
        }

        XCTAssertEqual(originalBook.id, duplicateBook.id)
        let fetchedBooks = try harness.modelContext.fetch(FetchDescriptor<Book>())
        XCTAssertEqual(fetchedBooks.count, 1)
    }

    func testDeleteRemovesBookArtifactsAndMetadata() async throws {
        let harness = try TestHarness()
        let sourceURL = try harness.makePDF(
            filename: "Hyperion.pdf",
            title: "Hyperion",
            author: "Dan Simmons",
            pageCount: 2
        )

        let result = try await harness.libraryService.importPDF(from: sourceURL, into: harness.modelContext)
        guard case .imported(let book, _) = result else {
            return XCTFail("Expected an imported book.")
        }

        harness.modelContext.insert(
            ReadingPosition(
                bookID: book.id,
                pageIndex: 1,
                x: 12,
                y: 18,
                zoomScale: 1.4
            )
        )
        harness.modelContext.insert(
            Bookmark(
                bookID: book.id,
                pageIndex: 1,
                x: 12,
                y: 18
            )
        )
        try harness.modelContext.save()

        try harness.libraryService.delete(book, from: harness.modelContext)

        XCTAssertFalse(harness.fileManager.fileExists(atPath: book.storedFileURL.path))
        XCTAssertEqual(try harness.modelContext.fetch(FetchDescriptor<Book>()).count, 0)
        XCTAssertEqual(try harness.modelContext.fetch(FetchDescriptor<ReadingPosition>()).count, 0)
        XCTAssertEqual(try harness.modelContext.fetch(FetchDescriptor<Bookmark>()).count, 0)
    }

    func testPersistAndRestorePositionRoundTripsPageAndZoom() async throws {
        let harness = try TestHarness()
        let sourceURL = try harness.makePDF(
            filename: "SnowCrash.pdf",
            title: "Snow Crash",
            author: "Neal Stephenson",
            pageCount: 4
        )

        let result = try await harness.libraryService.importPDF(from: sourceURL, into: harness.modelContext)
        guard case .imported(let book, _) = result else {
            return XCTFail("Expected an imported book.")
        }

        let pdfView = PDFView()
        let document = try XCTUnwrap(PDFDocument(url: book.storedFileURL))
        pdfView.document = document

        let targetPage = try XCTUnwrap(document.page(at: 2))
        pdfView.go(to: PDFDestination(page: targetPage, at: CGPoint(x: 24, y: 64)))
        pdfView.scaleFactor = 1.8

        try harness.resumeService.persistPosition(from: pdfView, for: book, modelContext: harness.modelContext)

        let secondView = PDFView()
        secondView.document = document
        harness.resumeService.restorePosition(for: book, in: secondView, modelContext: harness.modelContext)

        XCTAssertEqual(document.index(for: secondView.currentPage!), 2)
        XCTAssertEqual(secondView.scaleFactor, 1.8, accuracy: 0.01)
        XCTAssertEqual(book.progressPercent, 75)
    }
}

@MainActor
private struct TestHarness {
    let rootURL: URL
    let fileManager: FileManager
    let modelContext: ModelContext
    let libraryService: LibraryService
    let resumeService: ResumePositionService

    init(metadataProvider: BookMetadataProviding = StubMetadataProvider()) throws {
        fileManager = FileManager.default
        rootURL = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true, attributes: nil)

        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(
            for: Book.self,
            ReadingPosition.self,
            Bookmark.self,
            BookThumbnailState.self,
            configurations: configuration
        )

        modelContext = ModelContext(container)
        let directories = AppDirectories(rootURL: rootURL.appendingPathComponent("BooksAndMe", isDirectory: true))
        libraryService = LibraryService(
            directories: directories,
            fileManager: fileManager,
            thumbnailGenerator: StubThumbnailGenerator(),
            metadataProvider: metadataProvider
        )
        resumeService = ResumePositionService()
    }

    func makePDF(
        filename: String,
        title: String,
        author: String,
        pageCount: Int,
        pageText: String? = nil
    ) throws -> URL {
        let fileURL = rootURL.appendingPathComponent(filename, isDirectory: false)
        let document = PDFDocument()
        document.documentAttributes = [
            PDFDocumentAttribute.titleAttribute: title,
            PDFDocumentAttribute.authorAttribute: author
        ]
        if let pageText {
            document.documentAttributes?[PDFDocumentAttribute.subjectAttribute] = pageText
        }

        for pageIndex in 0..<pageCount {
            let image = NSImage(size: NSSize(width: 900, height: 1200))
            image.lockFocus()
            NSColor.white.setFill()
            NSBezierPath(rect: NSRect(x: 0, y: 0, width: 900, height: 1200)).fill()
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 64, weight: .bold),
                .foregroundColor: NSColor.black
            ]
            NSString(string: "Page \(pageIndex + 1)").draw(at: NSPoint(x: 80, y: 520), withAttributes: attributes)
            if let pageText, pageIndex == 0 {
                let isbnAttributes: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 28),
                    .foregroundColor: NSColor.black
                ]
                NSString(string: pageText).draw(at: NSPoint(x: 80, y: 360), withAttributes: isbnAttributes)
            }
            image.unlockFocus()

            let page = try XCTUnwrap(PDFPage(image: image))
            document.insert(page, at: document.pageCount)
        }

        XCTAssertTrue(document.write(to: fileURL))
        return fileURL
    }
}

@MainActor
private struct StubMetadataProvider: BookMetadataProviding {
    let results: [BookMetadata]

    init(metadata: BookMetadata?) {
        self.results = metadata.map { [$0] } ?? []
    }

    init(results: [BookMetadata] = []) {
        self.results = results
    }

    func search(for query: BookMetadataQuery, useCache: Bool) async -> [BookMetadata] {
        results
    }
}

@MainActor
private struct StubThumbnailGenerator: ThumbnailGenerating {
    func generateThumbnail(for book: Book, modelContext: ModelContext) async {}

    func cachedThumbnailURL(for book: Book, modelContext: ModelContext) -> URL? {
        nil
    }

    func removeThumbnail(for bookID: UUID, modelContext: ModelContext) {}
}
