import AppKit
import Combine
import Foundation

@MainActor
final class AppState: ObservableObject {
    @Published var selectedSidebar: SidebarItem = .dashboard
    @Published var selectedBookID: UUID?
    @Published var readerBookID: UUID?
    @Published var isReaderFullscreen = false
    @Published var isImportPresented = false
    @Published var errorMessage: String?
    @Published var pendingBookmarkID: UUID?
    @Published var identificationQueue: [PendingBookIdentification] = []

    var currentIdentification: PendingBookIdentification? {
        identificationQueue.first
    }

    func enqueueIdentification(bookID: UUID, candidates: [BookMetadata]) {
        guard candidates.count > 1 else { return }
        identificationQueue.append(
            PendingBookIdentification(bookID: bookID, candidates: candidates)
        )
    }

    func finishCurrentIdentification() {
        guard !identificationQueue.isEmpty else { return }
        identificationQueue.removeFirst()
    }

    func showDetails(for bookID: UUID) {
        selectedBookID = bookID
        if readerBookID == bookID {
            readerBookID = nil
        }
    }

    func showReader(for bookID: UUID, enterFullScreen: Bool = false) {
        selectedBookID = bookID
        readerBookID = bookID
        isReaderFullscreen = enterFullScreen
    }

    func openBookmark(bookID: UUID, bookmarkID: UUID) {
        selectedBookID = bookID
        readerBookID = bookID
        pendingBookmarkID = bookmarkID
        isReaderFullscreen = true
    }

    func closeReader() {
        readerBookID = nil
        pendingBookmarkID = nil
        isReaderFullscreen = false
    }
}

enum SidebarItem: String, CaseIterable, Identifiable {
    case dashboard
    case allBooks
    case recentlyOpened
    case bookmarks

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .dashboard:
            return "Dashboard"
        case .allBooks:
            return "All Books"
        case .recentlyOpened:
            return "Recently Opened"
        case .bookmarks:
            return "Bookmarks"
        }
    }

    var systemImage: String {
        switch self {
        case .dashboard:
            return "chart.bar.doc.horizontal"
        case .allBooks:
            return "books.vertical"
        case .recentlyOpened:
            return "clock.arrow.circlepath"
        case .bookmarks:
            return "bookmark"
        }
    }
}
