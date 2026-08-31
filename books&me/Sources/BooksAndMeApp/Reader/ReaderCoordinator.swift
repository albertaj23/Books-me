import AppKit
import Combine
import Foundation
import PDFKit
import QuartzCore
import SwiftData

@MainActor
final class ReaderCoordinator: NSObject, ObservableObject {
    @Published var currentPageIndex = 0
    @Published var pageCount = 0
    @Published var zoomScale: Double = 1
    @Published var searchQuery = ""
    @Published var searchResultPageIndexes: [Int] = []
    @Published var currentSearchResultIndex = 0
    @Published var isCurrentPageBookmarked = false
    @Published var loadError: String?

    let book: Book

    private let modelContext: ModelContext
    private let resumeService: ResumePositionService
    private let timeTrackerService = TimeTrackerService()
    private weak var pdfView: PDFView?
    private var didRestoreInitialPosition = false
    private var queuedBookmarkID: UUID?

    init(
        book: Book,
        modelContext: ModelContext,
        resumeService: ResumePositionService = ResumePositionService()
    ) {
        self.book = book
        self.modelContext = modelContext
        self.resumeService = resumeService
    }
    
    deinit {
        let tracker = timeTrackerService
        Task { @MainActor in
            tracker.stopTracking()
        }
    }

    func attach(pdfView: PDFView) {
        if self.pdfView !== pdfView {
            NotificationCenter.default.removeObserver(self)
            self.pdfView = pdfView
            registerObservers(for: pdfView)
        }

        configure(pdfView: pdfView)
        loadDocumentIfNeeded()
        restoreInitialPositionIfNeeded()
        refreshState()
        
        timeTrackerService.startTracking(book: book, pdfView: pdfView)
    }

    func applyPreferences(displayMode: ReaderDisplayMode, autoScales: Bool) {
        guard let pdfView else { return }

        let modeNeedsUpdate =
            pdfView.displayMode != displayMode.pdfDisplayMode ||
            pdfView.displaysAsBook != displayMode.displaysAsBook ||
            pdfView.displayDirection != displayMode.pdfDisplayDirection
        let autoScaleNeedsUpdate = pdfView.autoScales != autoScales

        guard modeNeedsUpdate || autoScaleNeedsUpdate else {
            return
        }

        pdfView.displayMode = displayMode.pdfDisplayMode
        pdfView.displaysAsBook = displayMode.displaysAsBook
        pdfView.displayDirection = displayMode.pdfDisplayDirection
        pdfView.autoScales = autoScales
        refreshState()
    }

    func previousPage() {
        animatePageTurn(direction: .fromLeft)
        pdfView?.goToPreviousPage(nil)
        handleViewportChange()
    }

    func nextPage() {
        animatePageTurn(direction: .fromRight)
        pdfView?.goToNextPage(nil)
        handleViewportChange()
    }

    func zoomIn() {
        setZoomScale(by: 1.2)
    }

    func zoomOut() {
        setZoomScale(by: 0.8)
    }

    static func clampedZoomScale(_ scale: Double, minScale: Double = 0.5, maxScale: Double = 5.0) -> Double {
        min(max(scale, minScale), maxScale)
    }

    func updateSearchQuery(_ query: String) {
        searchQuery = query
        rebuildSearchResults()
    }

    func jumpToNextSearchResult() {
        guard !searchResultPageIndexes.isEmpty else { return }
        currentSearchResultIndex = (currentSearchResultIndex + 1) % searchResultPageIndexes.count
        navigateToCurrentSearchResult()
    }

    func jumpToPreviousSearchResult() {
        guard !searchResultPageIndexes.isEmpty else { return }
        currentSearchResultIndex = (currentSearchResultIndex - 1 + searchResultPageIndexes.count) % searchResultPageIndexes.count
        navigateToCurrentSearchResult()
    }

    func toggleBookmark() {
        guard let pdfView, let candidate = resumeService.currentBookmarkCandidate(from: pdfView, for: book.id) else {
            return
        }

        if let existing = fetchBookmark(forPageIndex: candidate.pageIndex) {
            modelContext.delete(existing)
        } else {
            modelContext.insert(candidate)
        }

        try? modelContext.save()
        refreshState()
    }

    func queueBookmarkJump(bookmarkID: UUID) {
        queuedBookmarkID = bookmarkID
        jumpToQueuedBookmarkIfPossible()
    }

    private func configure(pdfView: PDFView) {
        pdfView.wantsLayer = true
        pdfView.autoScales = true
        pdfView.displaysPageBreaks = true
        pdfView.displayDirection = ReaderDisplayMode.singlePageContinuous.pdfDisplayDirection
        pdfView.minScaleFactor = 0.5
        pdfView.maxScaleFactor = 5
        pdfView.backgroundColor = .windowBackgroundColor
    }

    private func setZoomScale(by multiplier: Double) {
        guard let pdfView else { return }

        let currentScale = Double(pdfView.scaleFactor)
        let targetScale = Self.clampedZoomScale(currentScale * multiplier)
        pdfView.scaleFactor = CGFloat(targetScale)
        handleViewportChange()
    }

    private func animatePageTurn(direction: CATransitionSubtype) {
        guard let pdfView, let layer = pdfView.layer else { return }

        let transition = CATransition()
        transition.type = .push
        transition.subtype = direction
        transition.duration = 0.32
        transition.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(transition, forKey: "pageTurn")
    }

    private func loadDocumentIfNeeded() {
        guard let pdfView else { return }

        guard FileManager.default.fileExists(atPath: book.storedFileURL.path) else {
            pdfView.document = nil
            loadError = "This PDF is missing from the library folder."
            return
        }

        if pdfView.document?.documentURL?.path != book.storedFileURL.path {
            guard let document = PDFDocument(url: book.storedFileURL) else {
                pdfView.document = nil
                loadError = "This PDF could not be opened."
                return
            }
            pdfView.document = document
        }

        loadError = nil
        pageCount = pdfView.document?.pageCount ?? 0
    }

    private func restoreInitialPositionIfNeeded() {
        guard !didRestoreInitialPosition, let pdfView, pdfView.document != nil else {
            return
        }

        didRestoreInitialPosition = true
        resumeService.restorePosition(for: book, in: pdfView, modelContext: modelContext)
        jumpToQueuedBookmarkIfPossible()
    }

    private func registerObservers(for pdfView: PDFView) {
        let center = NotificationCenter.default
        center.addObserver(
            self,
            selector: #selector(handlePageOrScaleChange),
            name: .PDFViewPageChanged,
            object: pdfView
        )
        center.addObserver(
            self,
            selector: #selector(handlePageOrScaleChange),
            name: .PDFViewScaleChanged,
            object: pdfView
        )
        center.addObserver(
            self,
            selector: #selector(handleApplicationWillResignActive),
            name: NSApplication.willResignActiveNotification,
            object: nil
        )
    }

    @objc
    private func handlePageOrScaleChange() {
        handleViewportChange()
    }

    @objc
    private func handleApplicationWillResignActive() {
        persistPosition()
    }

    private func handleViewportChange() {
        refreshState()
        persistPosition()
        if let pdfView {
            timeTrackerService.handlePageChange(pdfView: pdfView)
        }
    }

    private func persistPosition() {
        guard let pdfView else { return }
        try? resumeService.persistPosition(from: pdfView, for: book, modelContext: modelContext)
    }

    private func refreshState() {
        guard let pdfView, let document = pdfView.document else {
            currentPageIndex = 0
            pageCount = 0
            zoomScale = 1
            isCurrentPageBookmarked = false
            return
        }

        pageCount = document.pageCount
        if let currentPage = pdfView.currentPage {
            currentPageIndex = document.index(for: currentPage)
        } else {
            currentPageIndex = 0
        }
        zoomScale = Double(pdfView.scaleFactor)
        isCurrentPageBookmarked = fetchBookmark(forPageIndex: currentPageIndex) != nil
    }

    private func rebuildSearchResults() {
        let trimmedQuery = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard
            !trimmedQuery.isEmpty,
            let document = pdfView?.document
        else {
            searchResultPageIndexes = []
            currentSearchResultIndex = 0
            return
        }

        searchResultPageIndexes = (0..<document.pageCount).compactMap { pageIndex in
            guard let text = document.page(at: pageIndex)?.string else { return nil }
            return text.localizedCaseInsensitiveContains(trimmedQuery) ? pageIndex : nil
        }
        currentSearchResultIndex = 0
        navigateToCurrentSearchResult()
    }

    private func navigateToCurrentSearchResult() {
        guard
            let pdfView,
            let document = pdfView.document,
            !searchResultPageIndexes.isEmpty
        else {
            return
        }

        let pageIndex = searchResultPageIndexes[currentSearchResultIndex]
        guard let page = document.page(at: pageIndex) else { return }
        pdfView.go(to: page)
        handleViewportChange()
    }

    private func jumpToQueuedBookmarkIfPossible() {
        guard
            let queuedBookmarkID,
            let pdfView,
            let bookmark = fetchBookmark(bookmarkID: queuedBookmarkID)
        else {
            return
        }

        resumeService.jump(to: bookmark, in: pdfView)
        self.queuedBookmarkID = nil
        handleViewportChange()
    }

    private func fetchBookmark(forPageIndex pageIndex: Int) -> Bookmark? {
        let bookID = book.id
        let descriptor = FetchDescriptor<Bookmark>(
            predicate: #Predicate<Bookmark> { bookmark in
                bookmark.bookID == bookID && bookmark.pageIndex == pageIndex
            }
        )
        return try? modelContext.fetch(descriptor).first
    }

    private func fetchBookmark(bookmarkID: UUID) -> Bookmark? {
        let bookID = book.id
        let id = bookmarkID
        let descriptor = FetchDescriptor<Bookmark>(
            predicate: #Predicate<Bookmark> { bookmark in
                bookmark.bookID == bookID && bookmark.id == id
            }
        )
        return try? modelContext.fetch(descriptor).first
    }
}
