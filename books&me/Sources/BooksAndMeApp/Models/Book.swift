import Foundation
import SwiftData

enum BookMetadataSource: String, Codable, CaseIterable {
    case openLibrary = "Open Library"
    case googleBooks = "Google Books"
}

@Model
final class Book {
    var id: UUID
    var title: String
    var workTitle: String?
    var author: String?
    var isbn: String?
    var publisher: String?
    var publicationYear: Int?
    var editionLabel: String?
    var coverSourceURL: String?
    var openLibraryEditionID: String?
    var openLibraryWorkID: String?
    var googleBooksVolumeID: String?
    var metadataSourceRawValue: String?
    var storedFilePath: String
    var originalFilename: String
    var storedFileHash: String
    var pageCount: Int
    var dateAdded: Date
    var lastOpenedAt: Date?
    var readingProgress: Double
    var timeSpentReading: TimeInterval = 0
    var chapterTimeData: [String: TimeInterval]?

    init(
        id: UUID = UUID(),
        title: String,
        workTitle: String? = nil,
        author: String? = nil,
        isbn: String? = nil,
        publisher: String? = nil,
        publicationYear: Int? = nil,
        editionLabel: String? = nil,
        coverSourceURL: String? = nil,
        openLibraryEditionID: String? = nil,
        openLibraryWorkID: String? = nil,
        googleBooksVolumeID: String? = nil,
        metadataSource: BookMetadataSource? = nil,
        storedFilePath: String,
        originalFilename: String,
        storedFileHash: String,
        pageCount: Int,
        dateAdded: Date = .now,
        lastOpenedAt: Date? = nil,
        readingProgress: Double = 0,
        timeSpentReading: TimeInterval = 0,
        chapterTimeData: [String: TimeInterval]? = nil
    ) {
        self.id = id
        self.title = title
        self.workTitle = workTitle
        self.author = author
        self.isbn = isbn
        self.publisher = publisher
        self.publicationYear = publicationYear
        self.editionLabel = editionLabel
        self.coverSourceURL = coverSourceURL
        self.openLibraryEditionID = openLibraryEditionID
        self.openLibraryWorkID = openLibraryWorkID
        self.googleBooksVolumeID = googleBooksVolumeID
        self.metadataSourceRawValue = metadataSource?.rawValue
        self.storedFilePath = storedFilePath
        self.originalFilename = originalFilename
        self.storedFileHash = storedFileHash
        self.pageCount = pageCount
        self.dateAdded = dateAdded
        self.lastOpenedAt = lastOpenedAt
        self.readingProgress = readingProgress
        self.timeSpentReading = timeSpentReading
        self.chapterTimeData = chapterTimeData
    }
}

extension Book {
    var metadataSource: BookMetadataSource? {
        get { metadataSourceRawValue.flatMap(BookMetadataSource.init(rawValue:)) }
        set { metadataSourceRawValue = newValue?.rawValue }
    }

    var storedFileURL: URL {
        URL(fileURLWithPath: storedFilePath)
    }

    var coverRemoteURL: URL? {
        guard let coverSourceURL else { return nil }
        return URL(string: coverSourceURL)
    }

    var progressPercent: Int {
        Int((readingProgress * 100).rounded())
    }

    func updateProgress(currentPageIndex: Int) {
        guard pageCount > 0 else {
            readingProgress = 0
            return
        }

        let progress = Double(currentPageIndex + 1) / Double(pageCount)
        readingProgress = min(max(progress, 0), 1)
    }

    var displayWorkTitle: String {
        let trimmed = workTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? title : trimmed
    }

    var lastReadLabel: String {
        guard let lastOpenedAt else {
            return "Not opened yet"
        }
        if Calendar.current.isDateInToday(lastOpenedAt) {
            return "Last read: Today"
        }
        if Calendar.current.isDateInYesterday(lastOpenedAt) {
            return "Last read: Yesterday"
        }
        return "Last read: \(lastOpenedAt.formatted(date: .abbreviated, time: .omitted))"
    }

    var relatedWorkKey: String? {
        guard let openLibraryWorkID, !openLibraryWorkID.isEmpty else {
            return nil
        }
        return "ol:\(openLibraryWorkID)"
    }

    func applyMetadata(_ metadata: BookMetadata) {
        title = metadata.title
        workTitle = metadata.workTitle ?? workTitle ?? metadata.title
        author = metadata.author ?? author
        isbn = metadata.isbn ?? isbn
        publisher = metadata.publisher ?? publisher
        publicationYear = metadata.publicationYear ?? publicationYear
        editionLabel = metadata.displayEditionLabel
        coverSourceURL = metadata.coverURL?.absoluteString ?? coverSourceURL
        openLibraryEditionID = metadata.openLibraryEditionID ?? openLibraryEditionID
        openLibraryWorkID = metadata.openLibraryWorkID ?? openLibraryWorkID
        googleBooksVolumeID = metadata.googleBooksVolumeID ?? googleBooksVolumeID
        metadataSource = metadata.source
    }
}
