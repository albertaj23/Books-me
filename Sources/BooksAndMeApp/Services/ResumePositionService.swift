import CoreGraphics
import Foundation
import PDFKit
import SwiftData

@MainActor
final class ResumePositionService {
    func persistPosition(from pdfView: PDFView, for book: Book, modelContext: ModelContext) throws {
        guard let document = pdfView.document else { return }

        let destination = pdfView.currentDestination
        let page = destination?.page ?? pdfView.currentPage
        guard let page else { return }

        let pageIndex = document.index(for: page)
        let point = destination?.point ?? .zero
        let zoomScale = Double(pdfView.scaleFactor)

        let bookID = book.id
        let descriptor = FetchDescriptor<ReadingPosition>(
            predicate: #Predicate<ReadingPosition> { position in
                position.bookID == bookID
            }
        )

        if let existing = try modelContext.fetch(descriptor).first {
            existing.pageIndex = pageIndex
            existing.x = point.x
            existing.y = point.y
            existing.zoomScale = zoomScale
            existing.updatedAt = .now
        } else {
            modelContext.insert(
                ReadingPosition(
                    bookID: bookID,
                    pageIndex: pageIndex,
                    x: point.x,
                    y: point.y,
                    zoomScale: zoomScale
                )
            )
        }

        book.lastOpenedAt = .now
        book.updateProgress(currentPageIndex: pageIndex)
        try modelContext.save()
    }

    func restorePosition(for book: Book, in pdfView: PDFView, modelContext: ModelContext) {
        guard let destination = destination(for: book.id, in: pdfView.document, modelContext: modelContext) else {
            return
        }

        if let position = fetchPosition(bookID: book.id, modelContext: modelContext), position.zoomScale > 0 {
            pdfView.scaleFactor = CGFloat(position.zoomScale)
        }
        pdfView.go(to: destination)
    }

    func jump(to bookmark: Bookmark, in pdfView: PDFView) {
        guard let document = pdfView.document, let page = document.page(at: bookmark.pageIndex) else {
            return
        }

        let destination = PDFDestination(
            page: page,
            at: CGPoint(x: bookmark.x, y: bookmark.y)
        )
        pdfView.go(to: destination)
    }

    func currentBookmarkCandidate(from pdfView: PDFView, for bookID: UUID) -> Bookmark? {
        guard let document = pdfView.document else { return nil }
        let destination = pdfView.currentDestination
        let page = destination?.page ?? pdfView.currentPage
        guard let page else { return nil }

        let pageIndex = document.index(for: page)
        let point = destination?.point ?? .zero
        return Bookmark(
            bookID: bookID,
            pageIndex: pageIndex,
            x: point.x,
            y: point.y
        )
    }

    func destination(for bookID: UUID, in document: PDFDocument?, modelContext: ModelContext) -> PDFDestination? {
        guard let document, let position = fetchPosition(bookID: bookID, modelContext: modelContext) else {
            return nil
        }
        guard let page = document.page(at: position.pageIndex) else { return nil }

        return PDFDestination(
            page: page,
            at: CGPoint(x: position.x, y: position.y)
        )
    }

    private func fetchPosition(bookID: UUID, modelContext: ModelContext) -> ReadingPosition? {
        let id = bookID
        let descriptor = FetchDescriptor<ReadingPosition>(
            predicate: #Predicate<ReadingPosition> { position in
                position.bookID == id
            }
        )
        return try? modelContext.fetch(descriptor).first
    }
}
