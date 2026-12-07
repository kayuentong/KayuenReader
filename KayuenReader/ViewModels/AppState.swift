import Foundation
import AppKit
import Combine
import PDFKit

@MainActor
final class AppState: ObservableObject {
    @Published var libraryPath: String?
    @Published var documents: [PDFDocumentItem] = []
    @Published var selectedDocumentID: String?
    @Published var notes: [NoteItem] = []
    @Published var mindNodes: [MindMapNodeItem] = []
    @Published var mindEdges: [MindMapEdgeItem] = []
    @Published var statusMessage: String = "就绪"
    @Published var focusNoteID: String?
    @Published var showMindMap: Bool = true
    @Published var pendingSelection: PendingHighlight?

    struct PendingHighlight {
        let pageIndex: Int
        let bounds: CGRect
        let selectedText: String
    }

    private let bookmarkStore = BookmarkStore()
    private var repository: AppRepository?
    private var libraryURL: URL?
    private var accessingLibrary = false

    var selectedDocument: PDFDocumentItem? {
        documents.first { $0.id == selectedDocumentID }
    }

    init() {
        bootstrap()
    }

    // Security-scoped access is released when the process exits; explicit stop
    // happens when the user picks a new folder.

    // MARK: - Bootstrap

    private func bootstrap() {
        do {
            let support = try FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
            let appDir = support.appendingPathComponent("KayuenReader", isDirectory: true)
            try FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
            let dbURL = appDir.appendingPathComponent(AppConstants.databaseFileName)
            let database = try Database(url: dbURL)
            repository = AppRepository(db: database)
            libraryPath = bookmarkStore.displayedPath
            try restoreLibrary()
        } catch {
            statusMessage = "初始化失败：\(error.localizedDescription)"
        }
    }

    private func restoreLibrary() throws {
        guard let url = try bookmarkStore.resolveLibraryFolder() else {
            statusMessage = "请先选择资料库文件夹"
            return
        }
        libraryURL = url
        accessingLibrary = true
        libraryPath = url.path
        rescanLibrary()
    }

    // MARK: - Library

    func pickLibraryFolder() {
        guard let url = LibraryFolderPicker.pickFolder() else { return }
        do {
            if accessingLibrary {
                libraryURL?.stopAccessingSecurityScopedResource()
                accessingLibrary = false
            }
            try bookmarkStore.saveLibraryFolder(url)
            guard url.startAccessingSecurityScopedResource() else {
                throw BookmarkError.accessDenied(url.path)
            }
            libraryURL = url
            accessingLibrary = true
            libraryPath = url.path
            try repository?.setMeta(key: "library_path", value: url.path)
            rescanLibrary()
            statusMessage = "已设置资料库：\(url.lastPathComponent)"
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func rescanLibrary() {
        guard let root = libraryURL else {
            statusMessage = "尚未选择资料库"
            return
        }
        let scanned = LibraryScanner.scan(root: root)
        do {
            // Preserve lastOpenedAt from DB when possible.
            let previous = Dictionary(uniqueKeysWithValues: (try repository?.listDocuments() ?? []).map { ($0.id, $0) })
            let merged = scanned.map { item -> PDFDocumentItem in
                var copy = item
                copy.lastOpenedAt = previous[item.id]?.lastOpenedAt
                return copy
            }
            try repository?.replaceDocuments(merged)
            documents = try repository?.listDocuments() ?? merged
            statusMessage = "扫描完成：\(documents.count) 个 PDF"
            if let selectedDocumentID,
               !documents.contains(where: { $0.id == selectedDocumentID }) {
                self.selectedDocumentID = nil
                notes = []
                mindNodes = []
                mindEdges = []
            }
        } catch {
            documents = scanned
            statusMessage = "扫描完成（写入数据库失败：\(error.localizedDescription)）"
        }
    }

    func openDocument(_ item: PDFDocumentItem) {
        selectedDocumentID = item.id
        focusNoteID = nil
        do {
            try repository?.markOpened(documentID: item.id)
            if let idx = documents.firstIndex(where: { $0.id == item.id }) {
                documents[idx].lastOpenedAt = Date()
            }
            try reloadAnnotations(for: item.id)
            statusMessage = "已打开：\(item.fileName)"
        } catch {
            statusMessage = "打开失败：\(error.localizedDescription)"
        }
    }

    func reloadAnnotations(for documentID: String) throws {
        notes = try repository?.listNotes(documentID: documentID) ?? []
        mindNodes = try repository?.listNodes(documentID: documentID) ?? []
        mindEdges = try repository?.listEdges(documentID: documentID) ?? []
    }

    // MARK: - Notes / highlights

    func beginHighlight(pageIndex: Int, bounds: CGRect, selectedText: String) {
        pendingSelection = PendingHighlight(pageIndex: pageIndex, bounds: bounds, selectedText: selectedText)
    }

    func cancelPendingHighlight() {
        pendingSelection = nil
    }

    func saveHighlight(noteBody: String, colorHex: String = AppConstants.defaultHighlightColor) {
        guard let documentID = selectedDocumentID,
              let pending = pendingSelection else { return }
        let now = Date()
        let note = NoteItem(
            id: UUID().uuidString,
            documentID: documentID,
            pageIndex: pending.pageIndex,
            rectX: pending.bounds.origin.x,
            rectY: pending.bounds.origin.y,
            rectWidth: pending.bounds.width,
            rectHeight: pending.bounds.height,
            selectedText: pending.selectedText,
            noteBody: noteBody,
            colorHex: colorHex,
            createdAt: now,
            updatedAt: now
        )
        do {
            try repository?.upsertNote(note)
            notes.append(note)
            notes.sort { ($0.pageIndex, $0.createdAt) < ($1.pageIndex, $1.createdAt) }

            ensureRootNode(documentID: documentID)

            // Auto-create a mind-map node for the new note.
            let offset = Double(mindNodes.filter { $0.noteID != nil }.count)
            let node = MindMapNodeItem(
                id: UUID().uuidString,
                documentID: documentID,
                noteID: note.id,
                title: noteTitle(from: note),
                posX: 80 + (offset.truncatingRemainder(dividingBy: 4)) * 180,
                posY: 80 + floor(offset / 4) * 100,
                createdAt: now
            )
            try repository?.upsertNode(node)
            mindNodes.append(node)
            if let root = mindNodes.first(where: { $0.noteID == nil }) {
                let edge = MindMapEdgeItem(
                    id: UUID().uuidString,
                    documentID: documentID,
                    fromNodeID: root.id,
                    toNodeID: node.id
                )
                try repository?.upsertEdge(edge)
                mindEdges.append(edge)
            }
            pendingSelection = nil
            statusMessage = "已保存标注（第 \(note.pageIndex + 1) 页）"
        } catch {
            statusMessage = "保存标注失败：\(error.localizedDescription)"
        }
    }

    func updateNoteBody(noteID: String, body: String) {
        guard let index = notes.firstIndex(where: { $0.id == noteID }) else { return }
        notes[index].noteBody = body
        notes[index].updatedAt = Date()
        do {
            try repository?.upsertNote(notes[index])
            if let nodeIndex = mindNodes.firstIndex(where: { $0.noteID == noteID }) {
                mindNodes[nodeIndex].title = noteTitle(from: notes[index])
                try repository?.upsertNode(mindNodes[nodeIndex])
            }
        } catch {
            statusMessage = "更新笔记失败：\(error.localizedDescription)"
        }
    }

    func deleteNote(noteID: String) {
        do {
            try repository?.deleteNote(id: noteID)
            notes.removeAll { $0.id == noteID }
            // Nodes referencing the note keep existing but lose link via FK SET NULL — refresh.
            if let documentID = selectedDocumentID {
                try reloadAnnotations(for: documentID)
            }
            statusMessage = "已删除标注"
        } catch {
            statusMessage = "删除失败：\(error.localizedDescription)"
        }
    }

    // MARK: - Mind map

    func ensureRootNode(documentID: String) {
        if mindNodes.contains(where: { $0.noteID == nil }) { return }
        let title = selectedDocument?.fileName ?? "文档"
        let root = MindMapNodeItem(
            id: UUID().uuidString,
            documentID: documentID,
            noteID: nil,
            title: title,
            posX: 40,
            posY: 40,
            createdAt: Date()
        )
        do {
            try repository?.upsertNode(root)
            // Link existing note nodes to root.
            var newEdges: [MindMapEdgeItem] = []
            for node in mindNodes where node.noteID != nil {
                let edge = MindMapEdgeItem(
                    id: UUID().uuidString,
                    documentID: documentID,
                    fromNodeID: root.id,
                    toNodeID: node.id
                )
                try repository?.upsertEdge(edge)
                newEdges.append(edge)
            }
            mindNodes.insert(root, at: 0)
            mindEdges.append(contentsOf: newEdges)
        } catch {
            statusMessage = "创建根节点失败：\(error.localizedDescription)"
        }
    }

    func addLooseMindNode(title: String) {
        guard let documentID = selectedDocumentID else { return }
        ensureRootNode(documentID: documentID)
        let offset = Double(mindNodes.count)
        let node = MindMapNodeItem(
            id: UUID().uuidString,
            documentID: documentID,
            noteID: nil,
            title: title,
            posX: 120 + offset * 20,
            posY: 160 + offset * 10,
            createdAt: Date()
        )
        do {
            try repository?.upsertNode(node)
            mindNodes.append(node)
            if let root = mindNodes.first(where: { $0.noteID == nil && $0.id != node.id }) {
                let edge = MindMapEdgeItem(
                    id: UUID().uuidString,
                    documentID: documentID,
                    fromNodeID: root.id,
                    toNodeID: node.id
                )
                try repository?.upsertEdge(edge)
                mindEdges.append(edge)
            }
        } catch {
            statusMessage = "添加节点失败：\(error.localizedDescription)"
        }
    }

    func moveNode(id: String, to point: CGPoint) {
        guard let index = mindNodes.firstIndex(where: { $0.id == id }) else { return }
        mindNodes[index].posX = point.x
        mindNodes[index].posY = point.y
        do {
            try repository?.upsertNode(mindNodes[index])
        } catch {
            statusMessage = "保存节点位置失败：\(error.localizedDescription)"
        }
    }

    func jumpToNode(_ node: MindMapNodeItem) {
        guard let noteID = node.noteID else {
            statusMessage = "该节点未关联 PDF 标注"
            return
        }
        focusNoteID = noteID
        statusMessage = "跳转到标注：\(node.title)"
    }

    func jumpToNote(_ note: NoteItem) {
        focusNoteID = note.id
    }

    private func noteTitle(from note: NoteItem) -> String {
        let raw = note.noteBody.isEmpty ? note.selectedText : note.noteBody
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "第 \(note.pageIndex + 1) 页标注" }
        return String(trimmed.prefix(40))
    }
}
