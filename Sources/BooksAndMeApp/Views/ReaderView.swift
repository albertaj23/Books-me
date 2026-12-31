import SwiftData
import SwiftUI

struct ReaderView: View {
    let book: Book
    let pendingBookmarkID: UUID?
    let onConsumePendingBookmark: () -> Void
    let onClose: () -> Void

    @AppStorage("readerDisplayMode") private var readerDisplayMode = ReaderDisplayMode.singlePageContinuous.rawValue
    @AppStorage("readerAutoScales") private var readerAutoScales = true
    @StateObject private var readerCoordinator: ReaderCoordinator
    @Environment(\.layoutBreakpoint) private var breakpoint
    @State private var isToolbarVisible = true
    @State private var hideToolbarTask: DispatchWorkItem?

    init(
        book: Book,
        modelContext: ModelContext,
        pendingBookmarkID: UUID?,
        onConsumePendingBookmark: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.book = book
        self.pendingBookmarkID = pendingBookmarkID
        self.onConsumePendingBookmark = onConsumePendingBookmark
        self.onClose = onClose
        _readerCoordinator = StateObject(
            wrappedValue: ReaderCoordinator(
                book: book,
                modelContext: modelContext
            )
        )
    }

    var body: some View {
        ZStack(alignment: .top) {
            if let loadError = readerCoordinator.loadError {
                StyledEmptyState(
                    title: "Unable to Open Book",
                    systemImage: "exclamationmark.triangle",
                    description: loadError
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                PDFKitView(
                    book: book,
                    readerCoordinator: readerCoordinator,
                    displayMode: ReaderDisplayMode(rawValue: readerDisplayMode) ?? .singlePageContinuous,
                    autoScales: readerAutoScales
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottomTrailing) {
                    pageBadge
                }
            }

            Rectangle()
                .fill(Color.clear)
                .frame(height: 86)
                .contentShape(Rectangle())
                .onHover { hovering in
                    if hovering {
                        triggerToolbarVisibility(true)
                    } else {
                        scheduleToolbarHide()
                    }
                }

            if isToolbarVisible {
                readerToolbar
                    .frame(maxWidth: .infinity, alignment: .top)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(book.title)
        .task {
            handlePendingBookmark(pendingBookmarkID)
        }
        .onChange(of: pendingBookmarkID) { _, newValue in
            handlePendingBookmark(newValue)
        }
        .onAppear {
            isToolbarVisible = true
        }
        .onDisappear {
            hideToolbarTask?.cancel()
            hideToolbarTask = nil
        }
    }

    // MARK: - Compact Toolbar

    private var readerToolbar: some View {
        HStack(spacing: 10) {
            // Close button
            Button {
                onClose()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
            }
            .buttonStyle(PillButtonStyle())
            .help("Close Reader")

            // Search field with capsule styling
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                TextField(
                    "Search",
                    text: Binding(
                        get: { readerCoordinator.searchQuery },
                        set: { readerCoordinator.updateSearchQuery($0) }
                    )
                )
                .textFieldStyle(.plain)
                .font(.system(.callout, design: .rounded))

                if !readerCoordinator.searchQuery.isEmpty {
                    Text(searchSummary)
                        .font(.system(.caption2, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(.ultraThinMaterial)
            )
            .overlay(
                Capsule()
                    .stroke(Color.white.opacity(0.1), lineWidth: 0.5)
            )
            .frame(maxWidth: 280)

            Spacer()

            // Navigation buttons – icon-only capsule group
            HStack(spacing: 2) {
                toolbarIconButton("chevron.left", help: "Previous Page") {
                    readerCoordinator.previousPage()
                }
                toolbarIconButton("chevron.right", help: "Next Page") {
                    readerCoordinator.nextPage()
                }
            }
            .padding(3)
            .background(Capsule().fill(.ultraThinMaterial))

            // Zoom group
            HStack(spacing: 2) {
                toolbarIconButton("minus.magnifyingglass", help: "Zoom Out") {
                    readerCoordinator.zoomOut()
                }
                toolbarIconButton("plus.magnifyingglass", help: "Zoom In") {
                    readerCoordinator.zoomIn()
                }
            }
            .padding(3)
            .background(Capsule().fill(.ultraThinMaterial))

            // Display Mode
            Menu {
                Picker("Display Mode", selection: $readerDisplayMode) {
                    ForEach(ReaderDisplayMode.allCases) { mode in
                        Text(mode.title).tag(mode.rawValue)
                    }
                }
            } label: {
                Image(systemName: "book.pages")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(PillButtonStyle())
            .help("Display Mode")

            // Bookmark
            Button {
                readerCoordinator.toggleBookmark()
            } label: {
                Image(systemName: readerCoordinator.isCurrentPageBookmarked ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(readerCoordinator.isCurrentPageBookmarked ? Color.accentColor : .secondary)
            }
            .buttonStyle(PillButtonStyle())
            .help(readerCoordinator.isCurrentPageBookmarked ? "Remove Bookmark" : "Add Bookmark")

            // Overflow menu for search nav + zoom info on narrow windows
            if breakpoint == .compact {
                overflowMenu
            } else {
                // Search navigation (visible at wider widths)
                if !readerCoordinator.searchQuery.isEmpty {
                    HStack(spacing: 2) {
                        toolbarIconButton("arrow.up", help: "Previous Match") {
                            readerCoordinator.jumpToPreviousSearchResult()
                        }
                        .disabled(readerCoordinator.searchResultPageIndexes.isEmpty)
                        toolbarIconButton("arrow.down", help: "Next Match") {
                            readerCoordinator.jumpToNextSearchResult()
                        }
                        .disabled(readerCoordinator.searchResultPageIndexes.isEmpty)
                    }
                    .padding(3)
                    .background(Capsule().fill(.ultraThinMaterial))
                }

                Text("Zoom \(Int(readerCoordinator.zoomScale * 100))%")
                    .font(.system(.caption2, design: .rounded, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    private func toolbarIconButton(_ systemName: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private var overflowMenu: some View {
        Menu {
            if !readerCoordinator.searchQuery.isEmpty {
                Button {
                    readerCoordinator.jumpToPreviousSearchResult()
                } label: {
                    Label("Previous Match", systemImage: "arrow.up")
                }
                .disabled(readerCoordinator.searchResultPageIndexes.isEmpty)

                Button {
                    readerCoordinator.jumpToNextSearchResult()
                } label: {
                    Label("Next Match", systemImage: "arrow.down")
                }
                .disabled(readerCoordinator.searchResultPageIndexes.isEmpty)

                Divider()
            }

            Text("Zoom \(Int(readerCoordinator.zoomScale * 100))%")
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 14, weight: .medium))
        }
        .buttonStyle(PillButtonStyle())
    }

    // MARK: - Page Badge

    @State private var badgeVisible = false

    private var pageBadge: some View {
        Text("Page \(readerCoordinator.currentPageIndex + 1) of \(max(readerCoordinator.pageCount, 1))")
            .font(.system(.caption, design: .rounded, weight: .semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(
                Capsule()
                    .stroke(Color.white.opacity(0.1), lineWidth: 0.5)
            )
            .padding(16)
            .opacity(badgeVisible ? 1 : 0)
            .offset(y: badgeVisible ? 0 : 10)
            .animation(.spring(response: 0.5, dampingFraction: 0.7), value: badgeVisible)
            .onAppear {
                Task { @MainActor in
                    badgeVisible = true
                }
            }
    }

    // MARK: - Helpers

    private var searchSummary: String {
        if readerCoordinator.searchResultPageIndexes.isEmpty {
            return "No matches"
        }
        return "\(readerCoordinator.currentSearchResultIndex + 1) of \(readerCoordinator.searchResultPageIndexes.count) pages"
    }

    private func handlePendingBookmark(_ bookmarkID: UUID?) {
        guard let bookmarkID else { return }
        readerCoordinator.queueBookmarkJump(bookmarkID: bookmarkID)
        onConsumePendingBookmark()
    }

    private func triggerToolbarVisibility(_ visible: Bool) {
        hideToolbarTask?.cancel()
        hideToolbarTask = nil

        withAnimation(.easeInOut(duration: 0.18)) {
            isToolbarVisible = visible
        }
    }

    private func scheduleToolbarHide() {
        hideToolbarTask?.cancel()

        let task = DispatchWorkItem {
            withAnimation(.easeInOut(duration: 0.18)) {
                isToolbarVisible = false
            }
        }

        hideToolbarTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: task)
    }

}
