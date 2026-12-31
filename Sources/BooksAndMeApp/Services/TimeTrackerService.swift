import Foundation
import PDFKit
import SwiftData

@MainActor
final class TimeTrackerService {
    private var trackingBook: Book?
    private var lastTickTime: Date?
    private var activeChapter: String?

    private var trackingTimer: Timer?
    private var chapterIndexMapping: [(label: String, startPage: Int)] = []

    static func detectChapterCandidates(fromText text: String, pageIndex: Int) -> [String] {
        let normalized = text
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let titlePatterns = [
            "^chapter\\s+[IVXLCDM0-9]+.*$",
            "^part\\s+[IVXLCDM0-9]+.*$",
            "^(preface|introduction|foreword|prologue|epilogue|afterword|appendix|acknowledgments|notes|conclusion)\\b.*$",
            "^[A-Z][A-Za-z0-9'&.,:;\\-() ]{2,80}$"
        ]

        var hits: [String] = []
        for rawLine in normalized {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, line.count <= 80 else { continue }

            let lowercase = line.lowercased()
            if lowercase.contains("contents") || lowercase.contains("index") || lowercase.contains("copyright") {
                continue
            }

            let isTitleCandidate = titlePatterns.contains { pattern in
                line.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
            }

            if isTitleCandidate || (line.count > 3 && line == line.capitalized && line.contains(" ")) {
                let cleaned = line
                    .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleaned.isEmpty {
                    hits.append(cleaned)
                }
            }
        }

        var deduped: [String] = []
        var seen: Set<String> = []
        for hit in hits {
            let key = hit.lowercased()
            if !seen.contains(key) {
                seen.insert(key)
                deduped.append(hit)
            }
        }

        return Array(deduped.prefix(4))
    }

    static func detectChapterIndex(from document: PDFDocument, limit: Int = 20) -> [(label: String, startPage: Int)] {
        let pageLimit = min(limit, document.pageCount)
        var detected: [(String, Int)] = []

        for pageIndex in 0..<pageLimit {
            guard let page = document.page(at: pageIndex) else { continue }
            let matches = Self.detectChapterCandidates(fromText: page.string ?? "", pageIndex: pageIndex)
            for match in matches {
                detected.append((match, pageIndex))
            }
        }

        return detected
            .sorted { $0.1 < $1.1 }
            .reduce(into: [(String, Int)]()) { result, item in
                let key = item.0.lowercased()
                if !result.contains(where: { $0.0.lowercased() == key }) {
                    result.append(item)
                }
            }
    }

    func startTracking(book: Book, pdfView: PDFView) {
        stopTracking()
        trackingBook = book
        lastTickTime = .now

        if let document = pdfView.document {
            if let outline = document.outlineRoot {
                chapterIndexMapping = extractChapters(from: outline, pdfDoc: document)
            }
            if chapterIndexMapping.isEmpty {
                chapterIndexMapping = Self.detectChapterIndex(from: document)
            }
        } else {
            chapterIndexMapping = []
        }

        updateActiveChapter(for: pdfView.currentPage, in: pdfView.document)

        trackingTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
    }

    func stopTracking() {
        trackingTimer?.invalidate()
        trackingTimer = nil
        trackingBook = nil
        lastTickTime = nil
        chapterIndexMapping = []
        activeChapter = nil
    }

    func handlePageChange(pdfView: PDFView) {
        updateActiveChapter(for: pdfView.currentPage, in: pdfView.document)
    }

    private func tick() {
        guard let book = trackingBook, let lastTime = lastTickTime else { return }
        let now = Date()
        let elapsed = now.timeIntervalSince(lastTime)
        lastTickTime = now

        book.timeSpentReading += elapsed

        if let activeChapter {
            if book.chapterTimeData == nil {
                book.chapterTimeData = [:]
            }
            book.chapterTimeData?[activeChapter, default: 0] += elapsed
        }
    }

    private func updateActiveChapter(for page: PDFPage?, in document: PDFDocument?) {
        guard let document, let page else { return }
        let pageIndex = document.index(for: page)

        var foundChapter: String? = nil
        for (i, chapter) in chapterIndexMapping.enumerated() {
            if pageIndex >= chapter.startPage {
                let nextStart = (i + 1 < chapterIndexMapping.count) ? chapterIndexMapping[i + 1].startPage : Int.max
                if pageIndex < nextStart {
                    foundChapter = chapter.label
                    break
                }
            }
        }
        activeChapter = foundChapter ?? "Introduction"
    }

    private func extractChapters(from outline: PDFOutline, pdfDoc: PDFDocument) -> [(String, Int)] {
        var mapping: [(String, Int)] = []
        for i in 0..<outline.numberOfChildren {
            if let child = outline.child(at: i) {
                let label = child.label ?? "Unknown"
                if let dest = child.destination, let page = dest.page {
                    mapping.append((label, pdfDoc.index(for: page)))
                } else if let action = child.action as? PDFActionGoTo, let page = action.destination.page {
                    mapping.append((label, pdfDoc.index(for: page)))
                }
                mapping.append(contentsOf: extractChapters(from: child, pdfDoc: pdfDoc))
            }
        }
        return mapping.sorted { $0.1 < $1.1 }
    }
}
