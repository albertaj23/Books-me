import AppKit
import Foundation
import PDFKit
import QuickLookThumbnailing
import SwiftData

@MainActor
protocol ThumbnailGenerating {
    func generateThumbnail(for book: Book, modelContext: ModelContext) async
    func cachedThumbnailURL(for book: Book, modelContext: ModelContext) -> URL?
    func removeThumbnail(for bookID: UUID, modelContext: ModelContext)
}

@MainActor
final class ThumbnailService: ThumbnailGenerating {
    private let directories: AppDirectories
    private let fileManager: FileManager

    init(
        directories: AppDirectories = .defaultLive(),
        fileManager: FileManager = .default
    ) {
        self.directories = directories
        self.fileManager = fileManager
    }

    func generateThumbnail(for book: Book, modelContext: ModelContext) async {
        do {
            try directories.prepare(fileManager: fileManager)
            let thumbnailURL = directories.thumbnailURL(for: book.id)
            let data = try await bestThumbnailData(for: book)

            try data.write(to: thumbnailURL, options: .atomic)
            let cacheKey = "\(book.storedFileHash)-\(book.pageCount)-\(book.coverSourceURL ?? "pdf")"

            if let state = fetchState(bookID: book.id, modelContext: modelContext) {
                state.thumbnailPath = thumbnailURL.path
                state.cacheKey = cacheKey
                state.generatedAt = .now
            } else {
                modelContext.insert(
                    BookThumbnailState(
                        bookID: book.id,
                        thumbnailPath: thumbnailURL.path,
                        cacheKey: cacheKey
                    )
                )
            }

            try modelContext.save()
        } catch {
            // Thumbnail generation should never block import or reading.
        }
    }

    func cachedThumbnailURL(for book: Book, modelContext: ModelContext) -> URL? {
        guard let state = fetchState(bookID: book.id, modelContext: modelContext) else {
            return nil
        }

        let url = state.thumbnailURL
        return fileManager.fileExists(atPath: url.path) ? url : nil
    }

    func removeThumbnail(for bookID: UUID, modelContext: ModelContext) {
        if let state = fetchState(bookID: bookID, modelContext: modelContext) {
            try? fileManager.removeItem(at: state.thumbnailURL)
            modelContext.delete(state)
            try? modelContext.save()
        }
    }

    private func fetchState(bookID: UUID, modelContext: ModelContext) -> BookThumbnailState? {
        let id = bookID
        let descriptor = FetchDescriptor<BookThumbnailState>(
            predicate: #Predicate<BookThumbnailState> { state in
                state.bookID == id
            }
        )
        return try? modelContext.fetch(descriptor).first
    }

    private func bestThumbnailData(for book: Book) async throws -> Data {
        if let coverURL = book.coverRemoteURL, let remoteData = try await remoteCoverData(from: coverURL) {
            return remoteData
        }

        let fileURL = book.storedFileURL
        do {
            let request = QLThumbnailGenerator.Request(
                fileAt: fileURL,
                size: CGSize(width: 320, height: 420),
                scale: NSScreen.main?.backingScaleFactor ?? 2,
                representationTypes: .thumbnail
            )
            return try await withCheckedThrowingContinuation { continuation in
                QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { thumbnail, error in
                    if let data = thumbnail?.nsImage.pngData() {
                        continuation.resume(returning: data)
                    } else {
                        continuation.resume(throwing: error ?? ThumbnailError.generationFailed)
                    }
                }
            }
        } catch {
            guard
                let document = PDFDocument(url: fileURL),
                let page = document.page(at: 0)
            else {
                throw error
            }

            guard let data = page.thumbnail(of: CGSize(width: 320, height: 420), for: .mediaBox).pngData() else {
                throw ThumbnailError.generationFailed
            }
            return data
        }
    }

    private func remoteCoverData(from url: URL) async throws -> Data? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, 200..<300 ~= httpResponse.statusCode else {
            return nil
        }
        guard !data.isEmpty, let image = NSImage(data: data), let pngData = image.pngData() else {
            return nil
        }
        return pngData
    }
}

private enum ThumbnailError: Error {
    case generationFailed
}

private extension NSImage {
    func pngData() -> Data? {
        guard let tiffData = tiffRepresentation else { return nil }
        guard let bitmap = NSBitmapImageRep(data: tiffData) else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }
}
