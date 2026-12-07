import Foundation
import AppKit

/// Persists a security-scoped bookmark so the app can reopen the user-chosen library folder.
final class BookmarkStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var displayedPath: String? {
        defaults.string(forKey: AppConstants.libraryPathKey)
    }

    func saveLibraryFolder(_ url: URL) throws {
        let data = try url.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        defaults.set(data, forKey: AppConstants.libraryBookmarkKey)
        defaults.set(url.path, forKey: AppConstants.libraryPathKey)
    }

    /// Resolves the saved bookmark and starts security-scoped access. Caller must stop access when done with the session.
    func resolveLibraryFolder() throws -> URL? {
        guard let data = defaults.data(forKey: AppConstants.libraryBookmarkKey) else {
            return nil
        }
        var isStale = false
        let url = try URL(
            resolvingBookmarkData: data,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        )
        if isStale {
            try saveLibraryFolder(url)
        }
        guard url.startAccessingSecurityScopedResource() else {
            throw BookmarkError.accessDenied(url.path)
        }
        return url
    }

    func clear() {
        defaults.removeObject(forKey: AppConstants.libraryBookmarkKey)
        defaults.removeObject(forKey: AppConstants.libraryPathKey)
    }
}

enum BookmarkError: LocalizedError {
    case accessDenied(String)

    var errorDescription: String? {
        switch self {
        case .accessDenied(let path):
            return "无法访问资料库文件夹：\(path)。请重新选择。"
        }
    }
}

enum LibraryFolderPicker {
    @MainActor
    static func pickFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.prompt = "选择资料库"
        panel.message = "选择包含 PDF 的本地文件夹（文件仍保留在原位置，不会复制进 App）"
        return panel.runModal() == .OK ? panel.url : nil
    }
}
