import SwiftUI

struct SettingsView: View {
    @AppStorage("preferredAppearance") private var preferredAppearance = AppAppearance.system.rawValue
    @AppStorage("readerDisplayMode") private var readerDisplayMode = ReaderDisplayMode.singlePageContinuous.rawValue
    @AppStorage("readerAutoScales") private var readerAutoScales = true
    @AppStorage("openBookAfterImport") private var openBookAfterImport = true
    @AppStorage("preferGridLayout") private var preferGridLayout = true

    var body: some View {
        Form {
            Section {
                Picker(selection: $preferredAppearance) {
                    ForEach(AppAppearance.allCases) { appearance in
                        Text(appearance.title).tag(appearance.rawValue)
                    }
                } label: {
                    Label("Color Scheme", systemImage: "paintpalette")
                }
                Toggle(isOn: $preferGridLayout) {
                    Label("Prefer grid layout in the library", systemImage: "square.grid.2x2")
                }
            } header: {
                Label("Appearance", systemImage: "eye")
                    .font(.system(.headline, design: .rounded))
            }

            Section {
                Picker(selection: $readerDisplayMode) {
                    ForEach(ReaderDisplayMode.allCases) { mode in
                        Text(mode.title).tag(mode.rawValue)
                    }
                } label: {
                    Label("Display Mode", systemImage: "book.pages")
                }
                Toggle(isOn: $readerAutoScales) {
                    Label("Auto scale PDFs on open", systemImage: "arrow.up.left.and.arrow.down.right")
                }
            } header: {
                Label("Reader Defaults", systemImage: "book")
                    .font(.system(.headline, design: .rounded))
            }

            Section {
                Toggle(isOn: $openBookAfterImport) {
                    Label("Open the most recently imported book automatically", systemImage: "arrow.right.doc.on.clipboard")
                }
                Text("Imported PDFs are copied into the app-managed library folder. Title, author, and cover art are identified through Open Library, with Google Books as a fallback. Covers are cached locally so the APIs are not queried every time the library opens.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Label("Import Behavior", systemImage: "square.and.arrow.down")
                    .font(.system(.headline, design: .rounded))
            }
        }
        .formStyle(.grouped)
        .padding(28)
        .frame(minWidth: 480, idealWidth: 540, maxWidth: 620)
    }
}
