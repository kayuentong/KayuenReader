import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        NavigationSplitView {
            LibrarySidebar()
                .navigationSplitViewColumnWidth(min: 200, ideal: 260, max: 360)
        } detail: {
            if appState.selectedDocument != nil {
                ReaderWorkspace()
            } else {
                EmptyLibraryPlaceholder()
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    appState.pickLibraryFolder()
                } label: {
                    Label("选择资料库", systemImage: "folder.badge.plus")
                }

                Button {
                    appState.rescanLibrary()
                } label: {
                    Label("重新扫描", systemImage: "arrow.clockwise")
                }
                .disabled(appState.libraryPath == nil)

                Toggle(isOn: $appState.showMindMap) {
                    Label("脑图", systemImage: "point.3.connected.trianglepath.dotted")
                }
                .toggleStyle(.button)
                .disabled(appState.selectedDocument == nil)
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 12) {
                Text(appState.statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                if let path = appState.libraryPath {
                    Text(path)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.bar)
        }
        .sheet(isPresented: Binding(
            get: { appState.pendingSelection != nil },
            set: { if !$0 { appState.cancelPendingHighlight() } }
        )) {
            if let pending = appState.pendingSelection {
                NoteEditorSheet(pending: pending)
                    .environmentObject(appState)
            }
        }
    }
}

private struct EmptyLibraryPlaceholder: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "books.vertical")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("KayuenReader")
                .font(.largeTitle.weight(.semibold))
            Text("选择一个本地文件夹作为资料库，PDF 会在原位置引用，不会复制进 App。")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            Button("选择资料库文件夹…") {
                appState.pickLibraryFolder()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        Form {
            Section("资料库") {
                LabeledContent("当前路径") {
                    Text(appState.libraryPath ?? "未设置")
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                Button("重新选择…") {
                    appState.pickLibraryFolder()
                }
            }
            Section("说明") {
                Text("标注、笔记与脑图保存在 Application Support 下的 SQLite 数据库中。PDF 文件本身仍留在你选择的资料库文件夹里。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 280)
        .padding()
    }
}
