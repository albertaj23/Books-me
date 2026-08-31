import PDFKit
import SwiftUI

struct PDFKitView: NSViewRepresentable {
    let book: Book
    @ObservedObject var readerCoordinator: ReaderCoordinator
    let displayMode: ReaderDisplayMode
    let autoScales: Bool

    func makeNSView(context: Context) -> PDFView {
        let pdfView = PDFView()
        readerCoordinator.attach(pdfView: pdfView)
        readerCoordinator.applyPreferences(displayMode: displayMode, autoScales: autoScales)
        return pdfView
    }

    func updateNSView(_ pdfView: PDFView, context: Context) {
        let documentURLPath = pdfView.document?.documentURL?.path
        if documentURLPath != book.storedFileURL.path {
            readerCoordinator.attach(pdfView: pdfView)
            return
        }

        let shouldApplyPreferences =
            pdfView.displayMode != displayMode.pdfDisplayMode ||
            pdfView.displaysAsBook != displayMode.displaysAsBook ||
            pdfView.autoScales != autoScales

        if shouldApplyPreferences {
            readerCoordinator.applyPreferences(displayMode: displayMode, autoScales: autoScales)
        }
    }
}
