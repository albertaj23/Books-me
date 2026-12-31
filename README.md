# Books & Me

`Books & Me` is a macOS-first SwiftUI reading app scaffolded around `PDFKit`, `SwiftData`, and local-first library management.

## What’s Included

- SwiftUI app shell with `NavigationSplitView`
- PDF reader bridge using `NSViewRepresentable` + `PDFView`
- Local import flow for PDFs with duplicate detection
- App-managed library storage under `Application Support`
- Resume position persistence with page + viewport coordinates
- Per-book bookmarks and book detail screens
- Thumbnail generation service with Quick Look fallback handling
- Unit tests for import, duplicate detection, deletion, and resume behavior

## Open In Xcode

This repository is set up as a Swift package with an executable app target, so you can open [Package.swift](Package.swift) directly in Xcode and run the macOS app target there.
