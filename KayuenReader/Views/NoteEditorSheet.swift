import SwiftUI

struct NoteEditorSheet: View {
    @EnvironmentObject private var appState: AppState
    let pending: AppState.PendingHighlight
    @State private var noteBody = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("新建标注")
                .font(.title2.weight(.semibold))

            LabeledContent("页码") {
                Text("第 \(pending.pageIndex + 1) 页")
            }

            GroupBox("选中文本") {
                ScrollView {
                    Text(pending.selectedText.isEmpty ? "（无文本，可能是图片区域）" : pending.selectedText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 120)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("笔记")
                TextEditor(text: $noteBody)
                    .font(.body)
                    .frame(minHeight: 100)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(Color.secondary.opacity(0.25))
                    )
            }

            HStack {
                Button("取消") {
                    appState.cancelPendingHighlight()
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("保存高亮") {
                    appState.saveHighlight(noteBody: noteBody)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 480, height: 420)
    }
}
