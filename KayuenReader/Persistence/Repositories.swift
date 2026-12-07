import Foundation
import SQLite3

final class AppRepository {
    private let db: Database

    init(db: Database) {
        self.db = db
    }

    // MARK: - Meta / settings

    func setMeta(key: String, value: String) throws {
        let statement = try db.prepare("""
            INSERT INTO meta(key, value) VALUES(?, ?)
            ON CONFLICT(key) DO UPDATE SET value = excluded.value;
            """)
        defer { sqlite3_finalize(statement) }
        try SQLBind.text(statement, 1, key)
        try SQLBind.text(statement, 2, value)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw DatabaseError.stepFailed(db.lastError())
        }
    }

    func getMeta(key: String) throws -> String? {
        let statement = try db.prepare("SELECT value FROM meta WHERE key = ? LIMIT 1;")
        defer { sqlite3_finalize(statement) }
        try SQLBind.text(statement, 1, key)
        if sqlite3_step(statement) == SQLITE_ROW {
            return SQLColumn.text(statement, 0)
        }
        return nil
    }

    // MARK: - Documents

    func upsertDocument(_ item: PDFDocumentItem) throws {
        let statement = try db.prepare("""
            INSERT INTO documents(id, file_name, relative_path, absolute_path, page_count, last_opened_at)
            VALUES(?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                file_name = excluded.file_name,
                relative_path = excluded.relative_path,
                absolute_path = excluded.absolute_path,
                page_count = excluded.page_count,
                last_opened_at = COALESCE(excluded.last_opened_at, documents.last_opened_at);
            """)
        defer { sqlite3_finalize(statement) }
        try SQLBind.text(statement, 1, item.id)
        try SQLBind.text(statement, 2, item.fileName)
        try SQLBind.text(statement, 3, item.relativePath)
        try SQLBind.text(statement, 4, item.absolutePath)
        try SQLBind.optionalDouble(statement, 5, item.pageCount.map(Double.init))
        try SQLBind.optionalDouble(statement, 6, item.lastOpenedAt?.timeIntervalSince1970)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw DatabaseError.stepFailed(db.lastError())
        }
    }

    func replaceDocuments(_ items: [PDFDocumentItem]) throws {
        try db.execute("BEGIN;")
        do {
            // Keep notes for docs that still exist; remove orphaned docs carefully.
            let keepIDs = Set(items.map(\.id))
            let existing = try listDocuments()
            for old in existing where !keepIDs.contains(old.id) {
                try deleteDocument(id: old.id)
            }
            for item in items {
                try upsertDocument(item)
            }
            try db.execute("COMMIT;")
        } catch {
            try? db.execute("ROLLBACK;")
            throw error
        }
    }

    func listDocuments() throws -> [PDFDocumentItem] {
        let statement = try db.prepare("""
            SELECT id, file_name, relative_path, absolute_path, page_count, last_opened_at
            FROM documents
            ORDER BY file_name COLLATE NOCASE;
            """)
        defer { sqlite3_finalize(statement) }
        var results: [PDFDocumentItem] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let pageCount = SQLColumn.optionalInt(statement, 4)
            let lastOpened = SQLColumn.optionalDouble(statement, 5).map { Date(timeIntervalSince1970: $0) }
            results.append(
                PDFDocumentItem(
                    id: SQLColumn.text(statement, 0),
                    fileName: SQLColumn.text(statement, 1),
                    relativePath: SQLColumn.text(statement, 2),
                    absolutePath: SQLColumn.text(statement, 3),
                    pageCount: pageCount,
                    lastOpenedAt: lastOpened
                )
            )
        }
        return results
    }

    func markOpened(documentID: String, at date: Date = Date()) throws {
        let statement = try db.prepare("UPDATE documents SET last_opened_at = ? WHERE id = ?;")
        defer { sqlite3_finalize(statement) }
        try SQLBind.double(statement, 1, date.timeIntervalSince1970)
        try SQLBind.text(statement, 2, documentID)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw DatabaseError.stepFailed(db.lastError())
        }
    }

    func deleteDocument(id: String) throws {
        let statement = try db.prepare("DELETE FROM documents WHERE id = ?;")
        defer { sqlite3_finalize(statement) }
        try SQLBind.text(statement, 1, id)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw DatabaseError.stepFailed(db.lastError())
        }
    }

    // MARK: - Notes

    func upsertNote(_ note: NoteItem) throws {
        let statement = try db.prepare("""
            INSERT INTO notes(
                id, document_id, page_index, rect_x, rect_y, rect_width, rect_height,
                selected_text, note_body, color_hex, created_at, updated_at
            ) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                page_index = excluded.page_index,
                rect_x = excluded.rect_x,
                rect_y = excluded.rect_y,
                rect_width = excluded.rect_width,
                rect_height = excluded.rect_height,
                selected_text = excluded.selected_text,
                note_body = excluded.note_body,
                color_hex = excluded.color_hex,
                updated_at = excluded.updated_at;
            """)
        defer { sqlite3_finalize(statement) }
        try SQLBind.text(statement, 1, note.id)
        try SQLBind.text(statement, 2, note.documentID)
        try SQLBind.int(statement, 3, note.pageIndex)
        try SQLBind.double(statement, 4, note.rectX)
        try SQLBind.double(statement, 5, note.rectY)
        try SQLBind.double(statement, 6, note.rectWidth)
        try SQLBind.double(statement, 7, note.rectHeight)
        try SQLBind.text(statement, 8, note.selectedText)
        try SQLBind.text(statement, 9, note.noteBody)
        try SQLBind.text(statement, 10, note.colorHex)
        try SQLBind.double(statement, 11, note.createdAt.timeIntervalSince1970)
        try SQLBind.double(statement, 12, note.updatedAt.timeIntervalSince1970)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw DatabaseError.stepFailed(db.lastError())
        }
    }

    func listNotes(documentID: String) throws -> [NoteItem] {
        let statement = try db.prepare("""
            SELECT id, document_id, page_index, rect_x, rect_y, rect_width, rect_height,
                   selected_text, note_body, color_hex, created_at, updated_at
            FROM notes
            WHERE document_id = ?
            ORDER BY page_index, created_at;
            """)
        defer { sqlite3_finalize(statement) }
        try SQLBind.text(statement, 1, documentID)
        var results: [NoteItem] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            results.append(
                NoteItem(
                    id: SQLColumn.text(statement, 0),
                    documentID: SQLColumn.text(statement, 1),
                    pageIndex: SQLColumn.int(statement, 2),
                    rectX: SQLColumn.double(statement, 3),
                    rectY: SQLColumn.double(statement, 4),
                    rectWidth: SQLColumn.double(statement, 5),
                    rectHeight: SQLColumn.double(statement, 6),
                    selectedText: SQLColumn.text(statement, 7),
                    noteBody: SQLColumn.text(statement, 8),
                    colorHex: SQLColumn.text(statement, 9),
                    createdAt: Date(timeIntervalSince1970: SQLColumn.double(statement, 10)),
                    updatedAt: Date(timeIntervalSince1970: SQLColumn.double(statement, 11))
                )
            )
        }
        return results
    }

    func deleteNote(id: String) throws {
        let statement = try db.prepare("DELETE FROM notes WHERE id = ?;")
        defer { sqlite3_finalize(statement) }
        try SQLBind.text(statement, 1, id)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw DatabaseError.stepFailed(db.lastError())
        }
    }

    // MARK: - Mind map

    func upsertNode(_ node: MindMapNodeItem) throws {
        let statement = try db.prepare("""
            INSERT INTO mind_nodes(id, document_id, note_id, title, pos_x, pos_y, created_at)
            VALUES(?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                note_id = excluded.note_id,
                title = excluded.title,
                pos_x = excluded.pos_x,
                pos_y = excluded.pos_y;
            """)
        defer { sqlite3_finalize(statement) }
        try SQLBind.text(statement, 1, node.id)
        try SQLBind.text(statement, 2, node.documentID)
        try SQLBind.optionalText(statement, 3, node.noteID)
        try SQLBind.text(statement, 4, node.title)
        try SQLBind.double(statement, 5, node.posX)
        try SQLBind.double(statement, 6, node.posY)
        try SQLBind.double(statement, 7, node.createdAt.timeIntervalSince1970)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw DatabaseError.stepFailed(db.lastError())
        }
    }

    func listNodes(documentID: String) throws -> [MindMapNodeItem] {
        let statement = try db.prepare("""
            SELECT id, document_id, note_id, title, pos_x, pos_y, created_at
            FROM mind_nodes
            WHERE document_id = ?
            ORDER BY created_at;
            """)
        defer { sqlite3_finalize(statement) }
        try SQLBind.text(statement, 1, documentID)
        var results: [MindMapNodeItem] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            results.append(
                MindMapNodeItem(
                    id: SQLColumn.text(statement, 0),
                    documentID: SQLColumn.text(statement, 1),
                    noteID: SQLColumn.optionalText(statement, 2),
                    title: SQLColumn.text(statement, 3),
                    posX: SQLColumn.double(statement, 4),
                    posY: SQLColumn.double(statement, 5),
                    createdAt: Date(timeIntervalSince1970: SQLColumn.double(statement, 6))
                )
            )
        }
        return results
    }

    func deleteNode(id: String) throws {
        let statement = try db.prepare("DELETE FROM mind_nodes WHERE id = ?;")
        defer { sqlite3_finalize(statement) }
        try SQLBind.text(statement, 1, id)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw DatabaseError.stepFailed(db.lastError())
        }
    }

    func upsertEdge(_ edge: MindMapEdgeItem) throws {
        let statement = try db.prepare("""
            INSERT INTO mind_edges(id, document_id, from_node_id, to_node_id)
            VALUES(?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                from_node_id = excluded.from_node_id,
                to_node_id = excluded.to_node_id;
            """)
        defer { sqlite3_finalize(statement) }
        try SQLBind.text(statement, 1, edge.id)
        try SQLBind.text(statement, 2, edge.documentID)
        try SQLBind.text(statement, 3, edge.fromNodeID)
        try SQLBind.text(statement, 4, edge.toNodeID)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw DatabaseError.stepFailed(db.lastError())
        }
    }

    func listEdges(documentID: String) throws -> [MindMapEdgeItem] {
        let statement = try db.prepare("""
            SELECT id, document_id, from_node_id, to_node_id
            FROM mind_edges
            WHERE document_id = ?;
            """)
        defer { sqlite3_finalize(statement) }
        try SQLBind.text(statement, 1, documentID)
        var results: [MindMapEdgeItem] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            results.append(
                MindMapEdgeItem(
                    id: SQLColumn.text(statement, 0),
                    documentID: SQLColumn.text(statement, 1),
                    fromNodeID: SQLColumn.text(statement, 2),
                    toNodeID: SQLColumn.text(statement, 3)
                )
            )
        }
        return results
    }

    func deleteEdge(id: String) throws {
        let statement = try db.prepare("DELETE FROM mind_edges WHERE id = ?;")
        defer { sqlite3_finalize(statement) }
        try SQLBind.text(statement, 1, id)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw DatabaseError.stepFailed(db.lastError())
        }
    }
}
