import SwiftUI

struct LibrarySidebar: View {
    @EnvironmentObject private var appState: AppState
    @State private var query = ""

    private var filtered: [PDFDocumentItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return appState.documents }
        return appState.documents.filter {
            $0.fileName.localizedCaseInsensitiveContains(q)
                || $0.relativePath.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            List(selection: Binding(
                get: { appState.selectedDocumentID },
                set: { id in
                    if let id, let item = appState.documents.first(where: { $0.id == id }) {
                        appState.openDocument(item)
                    } else {
                        appState.selectedDocumentID = nil
                    }
                }
            )) {
                Section {
                    if appState.libraryPath == nil {
                        Text("尚未选择资料库")
                            .foregroundStyle(.secondary)
                    } else if filtered.isEmpty {
                        Text(query.isEmpty ? "未找到 PDF" : "无匹配结果")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(filtered) { item in
                            DocumentRow(item: item)
                                .tag(item.id)
                        }
                    }
                } header: {
                    Text("PDF（\(filtered.count)）")
                }
            }
            .listStyle(.sidebar)
            .searchable(text: $query, placement: .sidebar, prompt: "搜索文件名")
        }
        .navigationTitle("资料库")
    }
}

private struct DocumentRow: View {
    let item: PDFDocumentItem

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.fileName)
                .lineLimit(2)
            HStack(spacing: 6) {
                if let pages = item.pageCount {
                    Text("\(pages) 页")
                }
                Text(item.relativePath)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}
