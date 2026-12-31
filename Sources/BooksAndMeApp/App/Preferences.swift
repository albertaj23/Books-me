import PDFKit
import SwiftUI

enum ReaderDisplayMode: String, CaseIterable, Identifiable {
    case singlePage
    case singlePageContinuous
    case twoUp
    case twoUpContinuous

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .singlePage:
            return "Single Page"
        case .singlePageContinuous:
            return "Single Page Continuous"
        case .twoUp:
            return "Two-Up"
        case .twoUpContinuous:
            return "Two-Up Continuous"
        }
    }

    var pdfDisplayMode: PDFDisplayMode {
        switch self {
        case .singlePage:
            return .singlePage
        case .singlePageContinuous:
            return .singlePageContinuous
        case .twoUp:
            return .twoUp
        case .twoUpContinuous:
            return .twoUpContinuous
        }
    }

    var pdfDisplayDirection: PDFDisplayDirection {
        switch self {
        case .singlePage, .twoUp:
            return .horizontal
        case .singlePageContinuous, .twoUpContinuous:
            return .vertical
        }
    }

    var displaysAsBook: Bool {
        switch self {
        case .twoUp, .twoUpContinuous:
            return true
        case .singlePage, .singlePageContinuous:
            return false
        }
    }
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .system:
            return "Follow System"
        case .light:
            return "Light"
        case .dark:
            return "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system:
            return nil
        case .light:
            return .light
        case .dark:
            return .dark
        }
    }
}
