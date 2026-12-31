import Foundation

struct PendingBookIdentification: Identifiable, Equatable {
    let id: UUID
    let bookID: UUID
    let candidates: [BookMetadata]

    init(bookID: UUID, candidates: [BookMetadata]) {
        self.id = bookID
        self.bookID = bookID
        self.candidates = candidates
    }
}
