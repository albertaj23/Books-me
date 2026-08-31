import SwiftUI

struct DashboardView: View {
    let books: [Book]
    let recentBooks: [Book]
    let thumbnailURL: (Book) -> URL?
    let onSelectBook: (Book) -> Void
    let onOpenBook: (Book) -> Void

    private var totalTimeSpent: TimeInterval {
        books.reduce(0) { $0 + $1.timeSpentReading }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Header
                VStack(alignment: .leading, spacing: 6) {
                    Text("Reading Dashboard")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    Text("Your reading stats and progress.")
                        .font(.system(.title3, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)

                // Total Time Card
                HStack {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Total Reading Time")
                            .font(.system(.headline, design: .rounded))
                            .foregroundStyle(.secondary)
                        Text(formattedTime(totalTimeSpent))
                            .font(.system(size: 42, weight: .bold, design: .rounded))
                            .foregroundStyle(DS.warmGradient)
                    }
                    Spacer()
                    Image(systemName: "clock.badge.checkmark.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(Color.accentColor.opacity(0.3))
                }
                .padding(20)
                .glassmorphicCard(isSelected: false, cornerRadius: DS.radiusLarge)
                .padding(.horizontal, 20)

                // Recently Read
                if !recentBooks.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Recently Read")
                            .font(.system(.title2, design: .rounded, weight: .semibold))
                            .padding(.horizontal, 20)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 18) {
                                ForEach(recentBooks.prefix(5)) { book in
                                    Button {
                                        onSelectBook(book)
                                        onOpenBook(book)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 12) {
                                            CoverImageView(
                                                fileURL: nil,
                                                remoteURL: thumbnailURL(book),
                                                cornerRadius: DS.radiusMedium
                                            )
                                            .frame(width: 140, height: 200)

                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(book.title)
                                                    .font(.system(.headline, design: .rounded))
                                                    .lineLimit(1)
                                                Text(book.lastReadLabel)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        .frame(width: 140)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.bottom, 18)
                        }
                    }
                }

                // Time per Book
                if !books.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Time per Book")
                            .font(.system(.title2, design: .rounded, weight: .semibold))
                            .padding(.horizontal, 20)

                        VStack(spacing: 10) {
                            ForEach(books.sorted(by: { $0.timeSpentReading > $1.timeSpentReading }).prefix(10)) { book in
                                if book.timeSpentReading > 0 {
                                    HStack {
                                        Text(book.title)
                                            .font(.system(.body, design: .rounded, weight: .medium))
                                            .lineLimit(1)
                                        Spacer()
                                        Text(formattedTime(book.timeSpentReading))
                                            .font(.system(.subheadline, design: .rounded, weight: .semibold))
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding()
                                    .glassmorphicCard(isSelected: false, cornerRadius: DS.radiusMedium)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Dashboard")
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
}
