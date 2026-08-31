import Foundation
import PDFKit

func extractChapters(from outline: PDFOutline, pdfDoc: PDFDocument) {
    for i in 0..<outline.numberOfChildren {
        if let child = outline.child(at: i) {
            let label = child.label ?? "Unknown"
            var pageIndex = -1
            if let dest = child.destination, let page = dest.page {
                pageIndex = pdfDoc.index(for: page)
            } else if let action = child.action as? PDFActionGoTo, let dest = action.destination, let page = dest.page {
                pageIndex = pdfDoc.index(for: page)
            }
            print("Chapter: \(label) starts at page \(pageIndex)")
            extractChapters(from: child, pdfDoc: pdfDoc)
        }
    }
}
