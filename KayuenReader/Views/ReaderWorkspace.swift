import SwiftUI

struct ReaderWorkspace: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        HSplitView {
            PDFReaderPane()
                .frame(minWidth: 420)

            if appState.showMindMap {
                MindMapPane()
                    .frame(minWidth: 280)
            } else {
                NotesListPane()
                    .frame(minWidth: 240, idealWidth: 280)
            }
        }
    }
}

struct NotesListPane: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("标注")
                    .font(.headline)
                Spacer()
                Text("\(appState.notes.count)")
                    .foregroundStyle(.secondary)
            }
            .padding(12)

            Divider()

            if appState.notes.isEmpty {
                ContentUnavailableView(
                    "暂无标注",
                    systemImage: "highlighter",
                    description: Text("在 PDF 中拖选文字，再创建高亮与笔记。")
                )
            } else {
                List(appState.notes) { note in
                    Button {
                        appState.jumpToNote(note)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("第 \(note.pageIndex + 1) 页")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(note.selectedText.isEmpty ? (note.noteBody.isEmpty ? "（空白标注）" : note.noteBody) : note.selectedText)
                                .lineLimit(3)
                                .multilineTextAlignment(.leading)
                            if !note.noteBody.isEmpty && !note.selectedText.isEmpty {
                                Text(note.noteBody)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("跳转到 PDF") { appState.jumpToNote(note) }
                        Button("删除", role: .destructive) { appState.deleteNote(noteID: note.id) }
                    }
                }
                .listStyle(.plain)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
