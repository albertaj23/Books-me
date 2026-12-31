import AppKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @AppStorage("openBookAfterImport") private var openBookAfterImport = true
    @Environment(\.modelContext) private var modelContext
    @Environment(\.layoutBreakpoint) private var breakpoint
    @EnvironmentObject private var appState: AppState
    @Query(sort: [SortDescriptor(\Book.dateAdded, order: .reverse)]) private var books: [Book]
    @Query(sort: [SortDescriptor(\Bookmark.createdAt, order: .reverse)]) private var bookmarks: [Bookmark]

    @State private var isImporting = false
    @State private var isSidebarCollapsed = false
    @State private var escapeMonitor: Any?
    @Namespace private var sidebarAnimation
    private let libraryService = LibraryService()

    var body: some View {
        Group {
            if appState.isReaderFullscreen, let readerBook = books.first(where: { $0.id == appState.readerBookID }) {
                ReaderView(
                    book: readerBook,
                    modelContext: modelContext,
                    pendingBookmarkID: appState.pendingBookmarkID,
                    onConsumePendingBookmark: {
                        appState.pendingBookmarkID = nil
                    },
                    onClose: {
                        appState.closeReader()
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    sidebar
                        .frame(width: isSidebarCollapsed ? 64 : 220, alignment: .leading)
                        .frame(maxHeight: .infinity)
                        .background(.clear)
                        .animation(.easeInOut(duration: 0.24), value: isSidebarCollapsed)

                    contentPane
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.clear)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(.easeInOut(duration: 0.22), value: isSidebarCollapsed)
            }
        }
        .onAppear {
            installEscapeMonitor()
        }
        .onDisappear {
            removeEscapeMonitor()
        }
        .fileImporter(
            isPresented: $appState.isImportPresented,
            allowedContentTypes: [.pdf],
            allowsMultipleSelection: true,
            onCompletion: handleFileImportResult
        )
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    appState.isImportPresented = true
                } label: {
                    Label("Import PDF", systemImage: "square.and.arrow.down")
                }

                if let selectedBook {
                    Button {
                        appState.showReader(for: selectedBook.id)
                    } label: {
                        Label("Open Reader", systemImage: "book")
                    }
                }

                if isImporting {
                    ProgressView()
                        .controlSize(.small)
                }
            }
        }
        .alert(
            "Something Went Wrong",
            isPresented: Binding(
                get: { appState.errorMessage != nil },
                set: { isPresented in
                    if !isPresented {
                        appState.errorMessage = nil
                    }
                }
            ),
            actions: {
                Button("OK", role: .cancel) {}
            },
            message: {
                Text(appState.errorMessage ?? "")
            }
        )
        .sheet(item: identificationSheetItem) { pending in
            if let book = books.first(where: { $0.id == pending.bookID }) {
                EditionPickerView(
                    bookTitle: book.displayWorkTitle,
                    candidates: pending.candidates,
                    onSelect: { metadata in
                        Task {
                            await applyIdentification(metadata, to: book)
                        }
                    },
                    onSkip: {
                        appState.finishCurrentIdentification()
                    }
                )
                .id(pending.bookID)
            } else {
                Color.clear
                    .onAppear {
                        appState.finishCurrentIdentification()
                    }
            }
        }
    }

    private var selectedBook: Book? {
        books.first { $0.id == appState.selectedBookID }
    }

    private var recentBooks: [Book] {
        books
            .filter { $0.lastOpenedAt != nil }
            .sorted { ($0.lastOpenedAt ?? .distantPast) > ($1.lastOpenedAt ?? .distantPast) }
    }

    private var booksByID: [UUID: Book] {
        Dictionary(uniqueKeysWithValues: books.map { ($0.id, $0) })
    }

    // MARK: - Custom Sidebar

    private var sidebar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.22)) {
                        isSidebarCollapsed.toggle()
                    }
                } label: {
                    Image(systemName: isSidebarCollapsed ? "chevron.right" : "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.primary.opacity(0.05)))
                }
                .buttonStyle(.plain)

                if !isSidebarCollapsed {
                    Image(systemName: "books.vertical.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(DS.warmGradient)
                    Text("Books & Me")
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .transition(.opacity.combined(with: .move(edge: .leading)))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 0)
            .padding(.leading, 0)
            .padding(.top, 10)
            .padding(.bottom, 8)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 4) {
                    ForEach(SidebarItem.allCases) { item in
                        sidebarButton(for: item)
                    }
                }
                .padding(.horizontal, 0)
                .padding(.vertical, 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if !isSidebarCollapsed {
                Button {
                    appState.isImportPresented = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 16, weight: .semibold))
                        Text("Import PDF")
                            .font(.system(.callout, design: .rounded, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(
                        Capsule()
                            .fill(DS.warmGradient)
                    )
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 0)
                .padding(.bottom, 10)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else {
                Button {
                    appState.isImportPresented = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(DS.warmGradient))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .padding(.bottom, 10)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.clear)
        .animation(.easeInOut(duration: 0.2), value: isSidebarCollapsed)
        .listStyle(.sidebar)
    }

    private func sidebarButton(for item: SidebarItem) -> some View {
        let isActive = appState.selectedSidebar == item
        let badgeCount = badgeValue(for: item)

        return Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                appState.selectedSidebar = item
            }
        } label: {
            HStack(spacing: isSidebarCollapsed ? 0 : 10) {
                Capsule()
                    .fill(isActive ? Color.accentColor : .clear)
                    .frame(width: 3, height: 20)
                    .matchedGeometryEffect(
                        id: isActive ? "sidebarIndicator" : "inactive-\(item.id)",
                        in: sidebarAnimation
                    )

                Image(systemName: item.systemImage)
                    .font(.system(size: 15, weight: isActive ? .semibold : .regular))
                    .foregroundStyle(isActive ? Color.accentColor : .secondary)
                    .frame(width: 22)
                    .symbolEffect(.bounce, value: appState.selectedSidebar)

                if !isSidebarCollapsed {
                    Text(item.title)
                        .font(.system(.body, design: .rounded, weight: isActive ? .semibold : .regular))
                        .foregroundStyle(isActive ? .primary : .secondary)
                        .lineLimit(1)
                        .layoutPriority(1)
                        .transition(.opacity.combined(with: .move(edge: .leading)))

                    Spacer(minLength: 0)

                    if badgeCount > 0 {
                        Text("\(badgeCount)")
                            .font(.system(.caption2, design: .rounded, weight: .bold))
                            .foregroundStyle(isActive ? .white : .secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(
                                Capsule()
                                    .fill(isActive ? Color.accentColor : Color.gray.opacity(0.2))
                            )
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: isSidebarCollapsed ? .center : .leading)
            .padding(.vertical, isSidebarCollapsed ? 9 : 8)
            .padding(.horizontal, 0)
            .padding(.leading, 0)
            .background(
                RoundedRectangle(cornerRadius: DS.radiusSmall)
                    .fill(isActive ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: DS.radiusSmall)
                    .stroke(isActive ? Color.accentColor.opacity(0.2) : .clear, lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .animation(.easeInOut(duration: 0.18), value: isSidebarCollapsed)
    }

    private func badgeValue(for item: SidebarItem) -> Int {
        switch item {
        case .dashboard: return 0
        case .allBooks: return books.count
        case .recentlyOpened: return recentBooks.count
        case .bookmarks: return bookmarks.count
        }
    }

    private func installEscapeMonitor() {
        removeEscapeMonitor()

        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53, self.appState.readerBookID != nil {
                DispatchQueue.main.async {
                    self.appState.closeReader()
                }
                return nil
            }
            return event
        }
    }

    private func removeEscapeMonitor() {
        if let escapeMonitor {
            NSEvent.removeMonitor(escapeMonitor)
            self.escapeMonitor = nil
        }
    }

    // MARK: - Content Pane

    @ViewBuilder
    private var contentPane: some View {
        switch appState.selectedSidebar {
        case .dashboard:
            DashboardView(
                books: books,
                recentBooks: recentBooks,
                thumbnailURL: thumbnailURL(for:),
                onSelectBook: { book in
                    appState.showDetails(for: book.id)
                },
                onOpenBook: { book in
                    appState.showReader(for: book.id, enterFullScreen: true)
                }
            )
        case .allBooks:
            LibraryView(
                title: "All Books",
                books: books,
                selectedBookID: appState.selectedBookID,
                thumbnailURL: thumbnailURL(for:),
                onSelectBook: { book in
                    appState.showDetails(for: book.id)
                },
                onOpenBook: { book in
                    appState.showReader(for: book.id, enterFullScreen: true)
                },
                onImportRequested: {
                    appState.isImportPresented = true
                },
                onDropURLs: { urls in
                    Task {
                        await importURLs(urls)
                    }
                }
            )
        case .recentlyOpened:
            LibraryView(
                title: "Recently Opened",
                books: recentBooks,
                selectedBookID: appState.selectedBookID,
                thumbnailURL: thumbnailURL(for:),
                onSelectBook: { book in
                    appState.showDetails(for: book.id)
                },
                onOpenBook: { book in
                    appState.showReader(for: book.id, enterFullScreen: true)
                },
                onImportRequested: {
                    appState.isImportPresented = true
                },
                onDropURLs: { urls in
                    Task {
                        await importURLs(urls)
                    }
                }
            )
        case .bookmarks:
            BookmarksView(
                bookmarks: bookmarks,
                booksByID: booksByID,
                onOpenBookmark: { bookmark in
                    appState.openBookmark(bookID: bookmark.bookID, bookmarkID: bookmark.id)
                }
            )
        }
    }

    // MARK: - Detail Pane

    @ViewBuilder
    private var detailPane: some View {
        if let readerBook = books.first(where: { $0.id == appState.readerBookID }) {
            ReaderView(
                book: readerBook,
                modelContext: modelContext,
                pendingBookmarkID: appState.pendingBookmarkID,
                onConsumePendingBookmark: {
                    appState.pendingBookmarkID = nil
                },
                onClose: {
                    appState.showDetails(for: readerBook.id)
                }
            )
            .id(readerBook.id)
        } else if let selectedBook {
            BookDetailView(
                book: selectedBook,
                thumbnailURL: thumbnailURL(for: selectedBook),
                bookmarks: bookmarks
                    .filter { $0.bookID == selectedBook.id }
                    .sorted { $0.createdAt > $1.createdAt },
                relatedEditions: relatedEditions(for: selectedBook),
                onOpenBook: {
                    appState.showReader(for: selectedBook.id, enterFullScreen: true)
                },
                onRevealBook: {
                    libraryService.reveal(selectedBook)
                },
                onDeleteBook: {
                    deleteBook(selectedBook)
                },
                onIdentifyBook: {
                    Task {
                        await identifyBook(selectedBook)
                    }
                },
                onOpenBookmark: { bookmark in
                    appState.openBookmark(bookID: selectedBook.id, bookmarkID: bookmark.id)
                },
                onOpenRelatedEdition: { related in
                    appState.showDetails(for: related.id)
                }
            )
        } else {
            StyledEmptyState(
                title: "Choose a Book",
                systemImage: "book.closed",
                description: "Import a PDF, select it from the library, and open it in the reader.",
                actionLabel: "Import PDF",
                action: { appState.isImportPresented = true }
            )
        }
    }

    // MARK: - Actions

    private func handleFileImportResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            Task {
                await importURLs(urls)
            }
        case .failure(let error):
            appState.errorMessage = error.localizedDescription
        }
    }

    private func importURLs(_ urls: [URL]) async {
        guard !urls.isEmpty else { return }

        isImporting = true
        defer { isImporting = false }

        appState.selectedSidebar = .allBooks
        var lastImportedBook: Book?

        for url in urls {
            do {
                let importResult = try await libraryService.importPDF(from: url, into: modelContext)
                lastImportedBook = importResult.book
                if case .needsSelection(let candidates) = importResult.identification {
                    appState.enqueueIdentification(bookID: importResult.book.id, candidates: candidates)
                }
            } catch {
                appState.errorMessage = error.localizedDescription
            }
        }

        guard let lastImportedBook else { return }
        appState.selectedBookID = lastImportedBook.id
        if openBookAfterImport {
            appState.showReader(for: lastImportedBook.id)
        }
    }

    private func deleteBook(_ book: Book) {
        do {
            try libraryService.delete(book, from: modelContext)
            if appState.selectedBookID == book.id {
                appState.selectedBookID = nil
            }
            if appState.readerBookID == book.id {
                appState.readerBookID = nil
            }
        } catch {
            appState.errorMessage = error.localizedDescription
        }
    }

    private func identifyBook(_ book: Book) async {
        let candidates = await libraryService.identificationCandidates(for: book, useCache: false)
        if candidates.isEmpty {
            appState.errorMessage = "No matching editions were found for this PDF."
            return
        }
        if candidates.count == 1, let metadata = candidates.first {
            await applyIdentification(metadata, to: book)
            return
        }
        appState.enqueueIdentification(bookID: book.id, candidates: candidates)
    }

    private func applyIdentification(_ metadata: BookMetadata, to book: Book) async {
        do {
            try await libraryService.applyMetadata(metadata, to: book, in: modelContext)
            if appState.currentIdentification?.bookID == book.id {
                appState.finishCurrentIdentification()
            }
        } catch {
            appState.errorMessage = error.localizedDescription
        }
    }

    private func relatedEditions(for book: Book) -> [Book] {
        guard let key = book.relatedWorkKey else { return [] }
        return books.filter { other in
            other.id != book.id && other.relatedWorkKey == key
        }
    }

    private var identificationSheetItem: Binding<PendingBookIdentification?> {
        Binding(
            get: { appState.currentIdentification },
            set: { newValue in
                if newValue == nil {
                    appState.finishCurrentIdentification()
                }
            }
        )
    }

    private func thumbnailURL(for book: Book) -> URL? {
        libraryService.cachedThumbnailURL(for: book, in: modelContext)
    }
}
