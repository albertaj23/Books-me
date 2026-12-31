import Foundation
import SwiftData

@Model
final class ReadingPosition {
    @Attribute(.unique) var bookID: UUID
    var pageIndex: Int
    var x: Double
    var y: Double
    var zoomScale: Double
    var updatedAt: Date

    init(
        bookID: UUID,
        pageIndex: Int,
        x: Double,
        y: Double,
        zoomScale: Double,
        updatedAt: Date = .now
    ) {
        self.bookID = bookID
        self.pageIndex = pageIndex
        self.x = x
        self.y = y
        self.zoomScale = zoomScale
        self.updatedAt = updatedAt
    }
}
