import SwiftUI

struct LibraryView: View {
    let title: String
    let books: [Book]
    let selectedBookID: UUID?
    let thumbnailURL: (Book) -> URL?
    let onSelectBook: (Book) -> Void
    let onOpenBook: (Book) -> Void
    let onImportRequested: () -> Void
    let onDropURLs: ([URL]) -> Void

    @AppStorage("preferGridLayout") private var preferGridLayout = true
    @Environment(\.layoutBreakpoint) private var breakpoint

    private var columns: [GridItem] {
        switch breakpoint {
        case .compact:
            return [GridItem(.adaptive(minimum: 160, maximum: 220), spacing: 16)]
        case .regular:
            return [GridItem(.adaptive(minimum: 190, maximum: 260), spacing: 18)]
        case .expanded:
            return [GridItem(.adaptive(minimum: 220, maximum: 280), spacing: 20)]
        }
    }

    var body: some View {
        Group {
            if books.isEmpty {
                StyledEmptyState(
                    title: "Your Library Is Empty",
                    systemImage: "books.vertical",
                    description: "Import a PDF to start building a local reading library.",
                    actionLabel: "Import PDF…",
                    action: onImportRequested
                )
            } else if preferGridLayout {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 20) {
                        ForEach(Array(books.enumerated()), id: \.element.id) { index, book in
                            BookCardView(
                                book: book,
                                thumbnailURL: thumbnailURL(book),
                                isSelected: selectedBookID == book.id,
                                onSelect: { onSelectBook(book) },
                                onOpen: { onOpenBook(book) }
                            )
                            .staggeredFadeIn(index: index)
                            .transition(.asymmetric(
                                insertion: .scale(scale: 0.92).combined(with: .opacity),
                                removal: .opacity
                            ))
                        }
                    }
                    .padding(.horizontal, breakpoint == .compact ? 12 : 18)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .animation(.spring(response: 0.4, dampingFraction: 0.8), value: books.map(\.id))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(books, id: \.id) { book in
                    Button {
                        onSelectBook(book)
                    } label: {
                        HStack(spacing: 14) {
                            CoverImageView(
                                fileURL: thumbnailURL(book),
                                remoteURL: nil,
                                cornerRadius: 8,
                                placeholderSymbolSize: 16
                            )
                            .frame(width: 40, height: 56)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(book.title)
                                    .font(.system(.headline, design: .rounded))
                                if let author = book.author, !author.isEmpty {
                                    Text(author)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            ProgressRing(
                                progress: book.readingProgress,
                                lineWidth: 2,
                                size: 26
                            )
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(
                        RoundedRectangle(cornerRadius: DS.radiusSmall)
                            .fill(selectedBookID == book.id ? Color.accentColor.opacity(0.1) : .clear)
                            .padding(.vertical, 1)
                    )
                    .onTapGesture(count: 2) {
                        onOpenBook(book)
                    }
                }
                .listStyle(.plain)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle(title)
        .dropDestination(for: URL.self) { urls, _ in
            guard !urls.isEmpty else { return false }
            onDropURLs(urls)
            return true
        }
    }
}
