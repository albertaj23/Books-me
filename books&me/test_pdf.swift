import Cocoa
import PDFKit

let view = PDFView()
if view.responds(to: Selector("usePageViewController:")) {
    print("Supports usePageViewController:")
} else {
    print("Does NOT support usePageViewController:")
}
