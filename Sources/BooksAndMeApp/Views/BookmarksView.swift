import SwiftUI

struct BookmarksView: View {
    let bookmarks: [Bookmark]
    let booksByID: [UUID: Book]
    let onOpenBookmark: (Bookmark) -> Void

    @State private var hoveredID: UUID?

    var body: some View {
        Group {
            if bookmarks.isEmpty {
                StyledEmptyState(
                    title: "No Bookmarks Yet",
                    systemImage: "bookmark",
                    description: "Save a page from the reader to create a quick return point."
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(Array(bookmarks.enumerated()), id: \.element.id) { index, bookmark in
                            Button {
                                onOpenBookmark(bookmark)
                            } label: {
                                HStack(spacing: 14) {
                                    Image(systemName: "bookmark.fill")
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundStyle(DS.warmGradient)
                                        .frame(width: 32)

                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(booksByID[bookmark.bookID]?.title ?? "Unknown Book")
                                            .font(.system(.headline, design: .rounded))
                                            .lineLimit(1)
                                        HStack(spacing: 8) {
                                            Text("Page \(bookmark.pageIndex + 1)")
                                                .font(.system(.subheadline, design: .rounded))
                                                .foregroundStyle(.secondary)
                                            if !bookmark.note.isEmpty {
                                                Text("·")
                                                    .foregroundStyle(.quaternary)
                                                Text(bookmark.note)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }
                                        }
                                    }

                                    Spacer()

                                    Image(systemName: "arrow.up.right")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.tertiary)
                                        .opacity(hoveredID == bookmark.id ? 1 : 0.4)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                                .glassmorphicCard(
                                    isSelected: hoveredID == bookmark.id,
                                    cornerRadius: DS.radiusMedium
                                )
                            }
                            .buttonStyle(.plain)
                            .onHover { hovered in
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    hoveredID = hovered ? bookmark.id : nil
                                }
                            }
                            .staggeredFadeIn(index: index)
                        }
                    }
                    .padding(18)
                }
            }
        }
        .navigationTitle("Bookmarks")
    }
}
