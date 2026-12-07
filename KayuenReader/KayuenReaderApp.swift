import SwiftUI

@main
struct KayuenReaderApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .frame(minWidth: 960, minHeight: 640)
        }
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("资料库") {
                Button("选择资料库文件夹…") {
                    appState.pickLibraryFolder()
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])

                Button("重新扫描 PDF") {
                    appState.rescanLibrary()
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            }
        }

        Settings {
            SettingsView()
                .environmentObject(appState)
        }
    }
}
