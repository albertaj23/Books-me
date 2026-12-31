import Foundation
import SwiftData

@Model
final class Bookmark {
    var id: UUID
    var bookID: UUID
    var pageIndex: Int
    var x: Double
    var y: Double
    var note: String
    var createdAt: Date

    init(
        id: UUID = UUID(),
        bookID: UUID,
        pageIndex: Int,
        x: Double,
        y: Double,
        note: String = "",
        createdAt: Date = .now
    ) {
        self.id = id
        self.bookID = bookID
        self.pageIndex = pageIndex
        self.x = x
        self.y = y
        self.note = note
        self.createdAt = createdAt
    }
}
