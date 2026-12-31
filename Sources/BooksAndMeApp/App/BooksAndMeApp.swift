import SwiftData
import SwiftUI

@main
struct BooksAndMeApp: App {
    @AppStorage("preferredAppearance") private var preferredAppearance = AppAppearance.system.rawValue
    @StateObject private var appState = AppState()
    private let persistenceController = PersistenceController.shared

    var body: some Scene {
        WindowGroup {
            GeometryReader { proxy in
                RootView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .environment(\.layoutBreakpoint, LayoutBreakpoint(width: proxy.size.width))
                    .environmentObject(appState)
                    .preferredColorScheme(
                        AppAppearance(rawValue: preferredAppearance)?.colorScheme
                    )
            }
        }
        .defaultSize(width: 1100, height: 720)
        .modelContainer(persistenceController.container)
        .commands {
            BooksAndMeCommands(appState: appState)
        }

        Settings {
            SettingsView()
                .environmentObject(appState)
                .preferredColorScheme(
                    AppAppearance(rawValue: preferredAppearance)?.colorScheme
                )
        }
    }
}

struct BooksAndMeCommands: Commands {
    @ObservedObject var appState: AppState
    @AppStorage("readerDisplayMode") private var readerDisplayMode = ReaderDisplayMode.singlePageContinuous.rawValue

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("Import PDF…") {
                appState.isImportPresented = true
            }
            .keyboardShortcut("o", modifiers: .command)
        }

        CommandMenu("Reader") {
            Button("Close Reader") {
                appState.closeReader()
            }
            .keyboardShortcut("w", modifiers: [.command, .shift])
            .disabled(appState.readerBookID == nil)
            
            Divider()

            Picker("Display Mode", selection: $readerDisplayMode) {
                ForEach(ReaderDisplayMode.allCases) { mode in
                    Text(mode.title).tag(mode.rawValue)
                }
            }
            .pickerStyle(.inline)
            .disabled(appState.readerBookID == nil)
        }
    }
}
