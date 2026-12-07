import Foundation
import PDFKit

enum LibraryScanner {
    /// Recursively finds PDFs under `root` and builds in-place document records.
    static func scan(root: URL) -> [PDFDocumentItem] {
        let fileManager = FileManager.default
        guard let enumerator = fileManager.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var items: [PDFDocumentItem] = []
        for case let fileURL as URL in enumerator {
            guard fileURL.pathExtension.lowercased() == "pdf" else { continue }
            let relative = relativePath(of: fileURL, to: root)
            let id = stableDocumentID(relativePath: relative)
            var pageCount: Int?
            if let doc = PDFDocument(url: fileURL) {
                pageCount = doc.pageCount
            }
            items.append(
                PDFDocumentItem(
                    id: id,
                    fileName: fileURL.lastPathComponent,
                    relativePath: relative,
                    absolutePath: fileURL.path,
                    pageCount: pageCount,
                    lastOpenedAt: nil
                )
            )
        }
        return items.sorted { $0.fileName.localizedCaseInsensitiveCompare($1.fileName) == .orderedAscending }
    }

    static func relativePath(of fileURL: URL, to root: URL) -> String {
        let rootPath = root.standardizedFileURL.path
        let filePath = fileURL.standardizedFileURL.path
        if filePath.hasPrefix(rootPath) {
            let sliced = String(filePath.dropFirst(rootPath.count))
            return sliced.hasPrefix("/") ? String(sliced.dropFirst()) : sliced
        }
        return fileURL.lastPathComponent
    }

    /// Stable ID based on relative path so notes survive rescans when the file stays in place.
    static func stableDocumentID(relativePath: String) -> String {
        let data = Data(relativePath.lowercased().utf8)
        return "doc_" + data.base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
            .trimmingCharacters(in: CharacterSet(charactersIn: "="))
    }
}
