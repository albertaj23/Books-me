import Foundation
import SwiftData

@Model
final class BookThumbnailState {
    @Attribute(.unique) var bookID: UUID
    var thumbnailPath: String
    var cacheKey: String
    var generatedAt: Date

    init(
        bookID: UUID,
        thumbnailPath: String,
        cacheKey: String,
        generatedAt: Date = .now
    ) {
        self.bookID = bookID
        self.thumbnailPath = thumbnailPath
        self.cacheKey = cacheKey
        self.generatedAt = generatedAt
    }
}

extension BookThumbnailState {
    var thumbnailURL: URL {
        URL(fileURLWithPath: thumbnailPath)
    }
}
