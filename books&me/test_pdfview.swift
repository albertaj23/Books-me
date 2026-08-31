import AppKit
import PDFKit

let view = PDFView()
let hasMethod = view.responds(to: Selector("usePageViewController:"))
print("Has usePageViewController: \(hasMethod)")
