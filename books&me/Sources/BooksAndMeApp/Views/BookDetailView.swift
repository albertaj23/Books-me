import SwiftUI

struct BookDetailView: View {
    let book: Book
    let thumbnailURL: URL?
    let bookmarks: [Bookmark]
    let relatedEditions: [Book]
    let onOpenBook: () -> Void
    let onRevealBook: () -> Void
    let onDeleteBook: () -> Void
    let onIdentifyBook: () -> Void
    let onOpenBookmark: (Bookmark) -> Void
    let onOpenRelatedEdition: (Book) -> Void

    @State private var isDeleteConfirmationPresented = false
    @Environment(\.layoutBreakpoint) private var breakpoint

    private var isNarrowDetail: Bool {
        breakpoint == .compact
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                heroSection
                    .staggeredFadeIn(index: 0)

                if let chapterTimeData = book.chapterTimeData, !chapterTimeData.isEmpty {
                    detailSection("Time by Chapter", index: 1) {
                        ForEach(chapterTimeData.sorted(by: { $0.value > $1.value }), id: \.key) { chapter, time in
                            DetailRow(label: chapter, value: formattedTime(time))
                        }
                    }
                }

                detailSection("Book Details", index: 2) {
                    DetailRow(label: "Original File", value: book.originalFilename)
                    DetailRow(label: "Work", value: book.displayWorkTitle)
                    if let isbn = book.isbn {
                        DetailRow(label: "ISBN", value: isbn)
                    }
                    if let publisher = book.publisher {
                        DetailRow(label: "Publisher", value: publisher)
                    }
                    if let publicationYear = book.publicationYear {
                        DetailRow(label: "Publication Year", value: String(publicationYear))
                    }
                    if let metadataSource = book.metadataSource {
                        DetailRow(label: "Identified Via", value: metadataSource.rawValue)
                    }
                    if let openLibraryWorkID = book.openLibraryWorkID {
                        DetailRow(label: "Open Library Work", value: openLibraryWorkID)
                    }
                    if let openLibraryEditionID = book.openLibraryEditionID {
                        DetailRow(label: "Open Library Edition", value: openLibraryEditionID)
                    }
                    if let googleBooksVolumeID = book.googleBooksVolumeID {
                        DetailRow(label: "Google Books Volume", value: googleBooksVolumeID)
                    }
                    DetailRow(label: "Stored Path", value: book.storedFileURL.path)
                    DetailRow(label: "Added", value: book.dateAdded.formatted(date: .abbreviated, time: .shortened))
                    DetailRow(label: "Last Opened", value: book.lastReadLabel)
                }

                if !relatedEditions.isEmpty {
                    detailSection("Other Editions in Your Library", index: 2) {
                        ForEach(relatedEditions, id: \.id) { related in
                            Button {
                                onOpenRelatedEdition(related)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(related.title)
                                            .font(.system(.headline, design: .rounded))
                                        Text(related.editionLabel ?? related.lastReadLabel)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "arrow.up.right.square")
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 6)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                detailSection("Bookmarks", index: 3) {
                    if bookmarks.isEmpty {
                        Text("Open the reader and save a page to create a bookmark.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(bookmarks, id: \.id) { bookmark in
                            Button {
                                onOpenBookmark(bookmark)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("Page \(bookmark.pageIndex + 1)")
                                            .font(.system(.headline, design: .rounded))
                                        Text(bookmark.createdAt.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "arrow.up.right.square")
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 6)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(breakpoint == .compact ? 18 : 28)
        }
        .navigationTitle(book.title)
        .confirmationDialog(
            "Delete this book from your library?",
            isPresented: $isDeleteConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                onDeleteBook()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The imported PDF, saved position, bookmarks, and thumbnail will be removed.")
        }
    }

    // MARK: - Hero Section

    @ViewBuilder
    private var heroSection: some View {
        if isNarrowDetail {
            // Vertical stacked layout for narrow detail pane
            VStack(spacing: 20) {
                CoverImageView(
                    fileURL: thumbnailURL,
                    remoteURL: book.coverRemoteURL,
                    cornerRadius: DS.radiusLarge,
                    placeholderSymbolSize: 52
                )
                .frame(width: 160, height: 220)
                .id(book.coverSourceURL ?? thumbnailURL?.path ?? book.id.uuidString)

                VStack(spacing: 12) {
                    titleAndMeta
                    readingProgressBar
                    actionButtons
                }
            }
            .frame(maxWidth: .infinity)
            .padding(DS.spacingLG)
            .background(heroBackground)
            .glassmorphicCard(cornerRadius: DS.radiusLarge)
        } else {
            // Wide side-by-side layout
            HStack(alignment: .top, spacing: 24) {
                CoverImageView(
                    fileURL: thumbnailURL,
                    remoteURL: book.coverRemoteURL,
                    cornerRadius: DS.radiusLarge,
                    placeholderSymbolSize: 52
                )
                .frame(width: 180, height: 250)
                .id(book.coverSourceURL ?? thumbnailURL?.path ?? book.id.uuidString)

                VStack(alignment: .leading, spacing: 12) {
                    titleAndMeta
                    readingProgressBar
                    actionButtons
                }
            }
            .padding(DS.spacingLG)
            .background(heroBackground)
            .glassmorphicCard(cornerRadius: DS.radiusLarge)
        }
    }

    private var titleAndMeta: some View {
        VStack(alignment: isNarrowDetail ? .center : .leading, spacing: 8) {
            Text(book.title)
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .multilineTextAlignment(isNarrowDetail ? .center : .leading)
            if let author = book.author, !author.isEmpty {
                Text(author)
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            if let editionLabel = book.editionLabel, !editionLabel.isEmpty {
                Text(editionLabel)
                    .font(.subheadline)
                    .foregroundStyle(.tertiary)
            }

            HStack(spacing: 16) {
                Label("\(book.pageCount) pages", systemImage: "doc.richtext")
                Label("\(book.progressPercent)% read", systemImage: "chart.bar")
                Label(bookmarks.count.description, systemImage: "bookmark")
                Label(formattedTime(book.timeSpentReading), systemImage: "clock")
            }
            .font(.system(.caption, design: .rounded))
            .foregroundStyle(.secondary)
            .padding(.top, 4)
        }
    }

    private func formattedTime(_ interval: TimeInterval) -> String {
        let hours = Int(interval) / 3600
        let minutes = (Int(interval) % 3600) / 60
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes)m"
        }
    }

    private var readingProgressBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Reading Progress")
                    .font(.system(.caption2, design: .rounded, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(book.progressPercent)%")
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.gray.opacity(0.15))
                        .frame(height: 6)
                    Capsule()
                        .fill(DS.warmGradient)
                        .frame(width: max(0, geo.size.width * CGFloat(book.readingProgress)), height: 6)
                        .animation(.spring(response: 0.6, dampingFraction: 0.8), value: book.readingProgress)
                }
            }
            .frame(height: 6)
        }
        .padding(.vertical, 4)
    }

    private var actionButtons: some View {
        let layout = isNarrowDetail
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))

        return layout {
            Button("Continue Reading") {
                onOpenBook()
            }
            .buttonStyle(PillButtonStyle(isProminent: true))

            Button("Identify Edition…") {
                onIdentifyBook()
            }
            .buttonStyle(PillButtonStyle())

            Button("Reveal in Finder") {
                onRevealBook()
            }
            .buttonStyle(PillButtonStyle())

            Button("Delete from Library") {
                isDeleteConfirmationPresented = true
            }
            .buttonStyle(PillButtonStyle())
            .foregroundStyle(.red)
        }
    }

    private var heroBackground: some View {
        RoundedRectangle(cornerRadius: DS.radiusLarge)
            .fill(
                LinearGradient(
                    colors: [
                        Color.accentColor.opacity(0.06),
                        Color.accentColor.opacity(0.02),
                        .clear
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
    }

    // MARK: - Detail Section

    @ViewBuilder
    private func detailSection<Content: View>(_ title: String, index: Int = 0, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.system(.title3, design: .rounded, weight: .semibold))
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.spacingLG)
        .glassmorphicCard(cornerRadius: DS.radiusLarge - 2)
        .staggeredFadeIn(index: index)
    }
}

private struct DetailRow: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(.caption, design: .rounded))
                .foregroundStyle(.secondary)
            Text(value)
                .textSelection(.enabled)
        }
    }
}
