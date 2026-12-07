import Foundation
import SQLite3

enum DatabaseError: LocalizedError {
    case openFailed(String)
    case prepareFailed(String)
    case stepFailed(String)
    case bindFailed

    var errorDescription: String? {
        switch self {
        case .openFailed(let s): return "无法打开数据库：\(s)"
        case .prepareFailed(let s): return "SQL 准备失败：\(s)"
        case .stepFailed(let s): return "SQL 执行失败：\(s)"
        case .bindFailed: return "SQL 参数绑定失败"
        }
    }
}

/// Thin SQLite3 wrapper — no third-party dependencies.
final class Database {
    private var db: OpaquePointer?

    init(url: URL) throws {
        let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
        let code = sqlite3_open_v2(url.path, &db, flags, nil)
        guard code == SQLITE_OK else {
            let message = String(cString: sqlite3_errmsg(db))
            throw DatabaseError.openFailed(message)
        }
        try execute("PRAGMA foreign_keys = ON;")
        try migrate()
    }

    deinit {
        if db != nil {
            sqlite3_close(db)
        }
    }

    func execute(_ sql: String) throws {
        var errorMessage: UnsafeMutablePointer<CChar>?
        let code = sqlite3_exec(db, sql, nil, nil, &errorMessage)
        if code != SQLITE_OK {
            let message = errorMessage.map { String(cString: $0) } ?? "unknown"
            sqlite3_free(errorMessage)
            throw DatabaseError.stepFailed(message)
        }
    }

    func prepare(_ sql: String) throws -> OpaquePointer {
        var statement: OpaquePointer?
        let code = sqlite3_prepare_v2(db, sql, -1, &statement, nil)
        guard code == SQLITE_OK, let statement else {
            throw DatabaseError.prepareFailed(String(cString: sqlite3_errmsg(db)))
        }
        return statement
    }

    func lastError() -> String {
        String(cString: sqlite3_errmsg(db))
    }

    private func migrate() throws {
        try execute("""
        CREATE TABLE IF NOT EXISTS meta (
            key TEXT PRIMARY KEY NOT NULL,
            value TEXT NOT NULL
        );

        CREATE TABLE IF NOT EXISTS documents (
            id TEXT PRIMARY KEY NOT NULL,
            file_name TEXT NOT NULL,
            relative_path TEXT NOT NULL UNIQUE,
            absolute_path TEXT NOT NULL,
            page_count INTEGER,
            last_opened_at REAL
        );

        CREATE TABLE IF NOT EXISTS notes (
            id TEXT PRIMARY KEY NOT NULL,
            document_id TEXT NOT NULL,
            page_index INTEGER NOT NULL,
            rect_x REAL NOT NULL,
            rect_y REAL NOT NULL,
            rect_width REAL NOT NULL,
            rect_height REAL NOT NULL,
            selected_text TEXT NOT NULL DEFAULT '',
            note_body TEXT NOT NULL DEFAULT '',
            color_hex TEXT NOT NULL,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL,
            FOREIGN KEY(document_id) REFERENCES documents(id) ON DELETE CASCADE
        );

        CREATE TABLE IF NOT EXISTS mind_nodes (
            id TEXT PRIMARY KEY NOT NULL,
            document_id TEXT NOT NULL,
            note_id TEXT,
            title TEXT NOT NULL,
            pos_x REAL NOT NULL,
            pos_y REAL NOT NULL,
            created_at REAL NOT NULL,
            FOREIGN KEY(document_id) REFERENCES documents(id) ON DELETE CASCADE,
            FOREIGN KEY(note_id) REFERENCES notes(id) ON DELETE SET NULL
        );

        CREATE TABLE IF NOT EXISTS mind_edges (
            id TEXT PRIMARY KEY NOT NULL,
            document_id TEXT NOT NULL,
            from_node_id TEXT NOT NULL,
            to_node_id TEXT NOT NULL,
            FOREIGN KEY(document_id) REFERENCES documents(id) ON DELETE CASCADE,
            FOREIGN KEY(from_node_id) REFERENCES mind_nodes(id) ON DELETE CASCADE,
            FOREIGN KEY(to_node_id) REFERENCES mind_nodes(id) ON DELETE CASCADE
        );

        CREATE INDEX IF NOT EXISTS idx_notes_document ON notes(document_id);
        CREATE INDEX IF NOT EXISTS idx_nodes_document ON mind_nodes(document_id);
        CREATE INDEX IF NOT EXISTS idx_edges_document ON mind_edges(document_id);
        """)
    }
}

// MARK: - Statement helpers

enum SQLBind {
    static func text(_ statement: OpaquePointer?, _ index: Int32, _ value: String) throws {
        let code = sqlite3_bind_text(statement, index, value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        guard code == SQLITE_OK else { throw DatabaseError.bindFailed }
    }

    static func double(_ statement: OpaquePointer?, _ index: Int32, _ value: Double) throws {
        guard sqlite3_bind_double(statement, index, value) == SQLITE_OK else { throw DatabaseError.bindFailed }
    }

    static func int(_ statement: OpaquePointer?, _ index: Int32, _ value: Int) throws {
        guard sqlite3_bind_int64(statement, index, Int64(value)) == SQLITE_OK else { throw DatabaseError.bindFailed }
    }

    static func null(_ statement: OpaquePointer?, _ index: Int32) throws {
        guard sqlite3_bind_null(statement, index) == SQLITE_OK else { throw DatabaseError.bindFailed }
    }

    static func optionalDouble(_ statement: OpaquePointer?, _ index: Int32, _ value: Double?) throws {
        if let value {
            try double(statement, index, value)
        } else {
            try null(statement, index)
        }
    }

    static func optionalText(_ statement: OpaquePointer?, _ index: Int32, _ value: String?) throws {
        if let value {
            try text(statement, index, value)
        } else {
            try null(statement, index)
        }
    }
}

enum SQLColumn {
    static func text(_ statement: OpaquePointer?, _ index: Int32) -> String {
        guard let cString = sqlite3_column_text(statement, index) else { return "" }
        return String(cString: cString)
    }

    static func optionalText(_ statement: OpaquePointer?, _ index: Int32) -> String? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL else { return nil }
        return text(statement, index)
    }

    static func double(_ statement: OpaquePointer?, _ index: Int32) -> Double {
        sqlite3_column_double(statement, index)
    }

    static func optionalDouble(_ statement: OpaquePointer?, _ index: Int32) -> Double? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL else { return nil }
        return double(statement, index)
    }

    static func int(_ statement: OpaquePointer?, _ index: Int32) -> Int {
        Int(sqlite3_column_int64(statement, index))
    }

    static func optionalInt(_ statement: OpaquePointer?, _ index: Int32) -> Int? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL else { return nil }
        return int(statement, index)
    }
}
