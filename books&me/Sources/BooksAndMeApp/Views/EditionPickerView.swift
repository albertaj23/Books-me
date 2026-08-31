import SwiftUI

struct EditionPickerView: View {
    let bookTitle: String
    let candidates: [BookMetadata]
    let onSelect: (BookMetadata) -> Void
    let onSkip: () -> Void

    @State private var selectedID: String?
    @State private var hoveredID: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Choose an edition")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                Text("Several published editions match \"\(bookTitle)\". Pick the cover that belongs with this PDF. You can change this later from the book details.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(Array(candidates.enumerated()), id: \.element.candidateID) { index, candidate in
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                selectedID = candidate.candidateID
                            }
                        } label: {
                            HStack(alignment: .top, spacing: 14) {
                                CoverImageView(
                                    fileURL: nil,
                                    remoteURL: candidate.coverURL,
                                    cornerRadius: DS.radiusSmall,
                                    placeholderSymbolSize: 22
                                )
                                .frame(width: 64, height: 88)

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(candidate.title)
                                        .font(.system(.headline, design: .rounded))
                                        .multilineTextAlignment(.leading)
                                    if let author = candidate.author, !author.isEmpty {
                                        Text(author)
                                            .foregroundStyle(.secondary)
                                    }
                                    Text(candidate.displayEditionLabel)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    if let isbn = candidate.isbn {
                                        Text("ISBN \(isbn)")
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                }

                                Spacer()

                                Image(
                                    systemName: selectedID == candidate.candidateID
                                        ? "checkmark.circle.fill"
                                        : "circle"
                                )
                                .foregroundStyle(
                                    selectedID == candidate.candidateID
                                        ? Color.accentColor
                                        : .secondary
                                )
                                .font(.title3)
                                .scaleEffect(selectedID == candidate.candidateID ? 1.15 : 1.0)
                                .animation(.spring(response: 0.3, dampingFraction: 0.6), value: selectedID)
                            }
                            .padding(14)
                            .glassmorphicCard(
                                isSelected: selectedID == candidate.candidateID,
                                cornerRadius: DS.radiusMedium
                            )
                            .scaleEffect(hoveredID == candidate.candidateID ? 1.01 : 1.0)
                            .animation(.easeInOut(duration: 0.2), value: hoveredID)
                        }
                        .buttonStyle(.plain)
                        .onHover { hovered in
                            hoveredID = hovered ? candidate.candidateID : nil
                        }
                        .staggeredFadeIn(index: index)
                    }
                }
            }

            HStack {
                Button("Keep PDF details") {
                    onSkip()
                }
                .buttonStyle(PillButtonStyle())

                Spacer()

                Button("Use this edition") {
                    if let selected {
                        onSelect(selected)
                    }
                }
                .buttonStyle(PillButtonStyle(isProminent: true))
                .keyboardShortcut(.defaultAction)
                .disabled(selected == nil)
            }
        }
        .padding(24)
        .frame(minWidth: 460, idealWidth: 560, maxWidth: 640)
        .frame(minHeight: 500, idealHeight: 620, maxHeight: 720)
        .onAppear {
            selectedID = candidates.first?.candidateID
        }
    }

    private var selected: BookMetadata? {
        candidates.first { $0.candidateID == selectedID }
    }
}

private extension BookMetadata {
    var candidateID: String {
        isbn
            ?? openLibraryEditionID
            ?? googleBooksVolumeID
            ?? coverURL?.absoluteString
            ?? "\(title)-\(displayEditionLabel)"
    }
}
