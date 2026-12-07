import Foundation
import CoreGraphics

/// A PDF referenced in-place from the user's library folder (not copied into the sandbox).
struct PDFDocumentItem: Identifiable, Hashable {
    let id: String
    var fileName: String
    var relativePath: String
    var absolutePath: String
    var pageCount: Int?
    var lastOpenedAt: Date?
}

struct NoteItem: Identifiable, Hashable {
    let id: String
    var documentID: String
    var pageIndex: Int
    /// PDF page bounds in PDFKit page coordinate space.
    var rectX: Double
    var rectY: Double
    var rectWidth: Double
    var rectHeight: Double
    var selectedText: String
    var noteBody: String
    var colorHex: String
    var createdAt: Date
    var updatedAt: Date

    var rect: CGRect {
        CGRect(x: rectX, y: rectY, width: rectWidth, height: rectHeight)
    }
}

struct MindMapNodeItem: Identifiable, Hashable {
    let id: String
    var documentID: String
    var noteID: String?
    var title: String
    var posX: Double
    var posY: Double
    var createdAt: Date
}

struct MindMapEdgeItem: Identifiable, Hashable {
    let id: String
    var documentID: String
    var fromNodeID: String
    var toNodeID: String
}

enum AppConstants {
    static let defaultHighlightColor = "#F6C945"
    static let databaseFileName = "kayuenreader.sqlite"
    static let libraryBookmarkKey = "libraryFolderBookmark"
    static let libraryPathKey = "libraryFolderPath"
}
