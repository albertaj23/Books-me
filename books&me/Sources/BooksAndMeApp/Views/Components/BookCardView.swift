import AppKit
import SwiftUI

struct BookCardView: View {
    let book: Book
    let thumbnailURL: URL?
    let isSelected: Bool
    let onSelect: () -> Void
    let onOpen: () -> Void

    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                CoverImageView(
                    fileURL: thumbnailURL,
                    remoteURL: nil,
                    cornerRadius: DS.radiusMedium,
                    placeholderSymbolSize: 40
                )
                .aspectRatio(0.72, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .frame(height: 220)
                .id(book.coverSourceURL ?? thumbnailURL?.path ?? book.id.uuidString)

                // Progress ring overlay
                if book.readingProgress > 0 {
                    ProgressRing(
                        progress: book.readingProgress,
                        lineWidth: 2.5,
                        size: 30
                    )
                    .padding(8)
                    .background(
                        Circle()
                            .fill(.ultraThinMaterial)
                            .frame(width: 36, height: 36)
                    )
                    .padding(6)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(book.title)
                    .font(.system(.headline, design: .rounded))
                    .lineLimit(2)
                if let author = book.author, !author.isEmpty {
                    Text(author)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if let editionLabel = book.editionLabel, !editionLabel.isEmpty {
                    Text(editionLabel)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
                HStack {
                    Text("\(book.progressPercent)% · \(book.pageCount) pages")
                    Spacer()
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                Text(book.lastReadLabel)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(DS.spacingMD)
        .glassmorphicCard(isSelected: isSelected, cornerRadius: DS.radiusLarge)
        .overlay(
            RoundedRectangle(cornerRadius: DS.radiusLarge)
                .fill(isSelected ? Color.accentColor.opacity(0.06) : .clear)
        )
        .scaleEffect(isHovered ? 1.03 : 1.0)
        .shadow(
            color: isHovered ? Color.accentColor.opacity(0.18) : .black.opacity(0.04),
            radius: isHovered ? 14 : 6,
            y: isHovered ? 6 : 3
        )
        .animation(.spring(response: 0.35, dampingFraction: 0.7), value: isHovered)
        .contentShape(RoundedRectangle(cornerRadius: DS.radiusLarge))
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture {
            onSelect()
            onOpen()
        }
    }
}
