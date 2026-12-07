import SwiftUI
import PDFKit
import AppKit

struct PDFReaderPane: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if let doc = appState.selectedDocument {
                    Text(doc.fileName)
                        .font(.headline)
                        .lineLimit(1)
                }
                Spacer()
                Button("从选区创建标注") {
                    NotificationCenter.default.post(name: .kayuenCaptureSelection, object: nil)
                }
                .help("先在 PDF 中拖选文字，再点此按钮（或 ⌘⇧H）")
                .keyboardShortcut("h", modifiers: [.command, .shift])
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider()

            if let path = appState.selectedDocument?.absolutePath {
                PDFKitRepresentable(
                    documentURL: URL(fileURLWithPath: path),
                    notes: appState.notes,
                    focusNoteID: appState.focusNoteID
                ) { page, bounds, text in
                    appState.beginHighlight(pageIndex: page, bounds: bounds, selectedText: text)
                }
            } else {
                ContentUnavailableView("无法打开 PDF", systemImage: "exclamationmark.triangle")
            }
        }
    }
}

struct PDFKitRepresentable: NSViewRepresentable {
    let documentURL: URL
    let notes: [NoteItem]
    let focusNoteID: String?
    var onCreateHighlight: (Int, CGRect, String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onCreateHighlight: onCreateHighlight)
    }

    func makeNSView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.backgroundColor = NSColor.textBackgroundColor
        context.coordinator.pdfView = pdfView
        context.coordinator.installCaptureObserver()

        if let document = PDFDocument(url: documentURL) {
            pdfView.document = document
            Self.apply(notes: notes, to: document)
        }
        return pdfView
    }

    func updateNSView(_ pdfView: PDFView, context: Context) {
        context.coordinator.onCreateHighlight = onCreateHighlight

        if pdfView.document?.documentURL != documentURL {
            pdfView.document = PDFDocument(url: documentURL)
            context.coordinator.lastFocusedNoteID = nil
        }

        if let document = pdfView.document {
            Self.apply(notes: notes, to: document)
        }

        if let focusNoteID,
           let note = notes.first(where: { $0.id == focusNoteID }),
           context.coordinator.lastFocusedNoteID != focusNoteID,
           let page = pdfView.document?.page(at: note.pageIndex) {
            context.coordinator.lastFocusedNoteID = focusNoteID
            pdfView.go(to: PDFDestination(page: page, at: CGPoint(x: note.rect.midX, y: note.rect.maxY + 12)))
        }
    }

    static func dismantleNSView(_ nsView: PDFView, coordinator: Coordinator) {
        coordinator.removeCaptureObserver()
    }

    private static func apply(notes: [NoteItem], to document: PDFDocument) {
        for pageIndex in 0..<document.pageCount {
            guard let page = document.page(at: pageIndex) else { continue }
            for annotation in page.annotations where annotation.userName?.hasPrefix("kayuen-") == true {
                page.removeAnnotation(annotation)
            }
        }
        for note in notes {
            guard let page = document.page(at: note.pageIndex) else { continue }
            let annotation = PDFAnnotation(bounds: note.rect, forType: .highlight, withProperties: nil)
            annotation.color = NSColor(hex: note.colorHex).withAlphaComponent(0.45)
            annotation.userName = "kayuen-\(note.id)"
            annotation.contents = note.noteBody.isEmpty ? note.selectedText : note.noteBody
            page.addAnnotation(annotation)
        }
    }

    final class Coordinator {
        var onCreateHighlight: (Int, CGRect, String) -> Void
        weak var pdfView: PDFView?
        var lastFocusedNoteID: String?
        private var observer: NSObjectProtocol?

        init(onCreateHighlight: @escaping (Int, CGRect, String) -> Void) {
            self.onCreateHighlight = onCreateHighlight
        }

        func installCaptureObserver() {
            removeCaptureObserver()
            observer = NotificationCenter.default.addObserver(
                forName: .kayuenCaptureSelection,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.captureCurrentSelection()
            }
        }

        func removeCaptureObserver() {
            if let observer {
                NotificationCenter.default.removeObserver(observer)
                self.observer = nil
            }
        }

        func captureCurrentSelection() {
            guard let pdfView,
                  let selection = pdfView.currentSelection,
                  let page = selection.pages.first,
                  let document = pdfView.document else { return }

            let bounds = selection.bounds(for: page)
            guard !bounds.isNull, bounds.width > 1, bounds.height > 1 else { return }
            let pageIndex = document.index(for: page)
            let text = selection.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            onCreateHighlight(pageIndex, bounds, text)
        }
    }
}

extension NSColor {
    convenience init(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        var rgb: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&rgb)
        let r = CGFloat((rgb & 0xFF0000) >> 16) / 255
        let g = CGFloat((rgb & 0x00FF00) >> 8) / 255
        let b = CGFloat(rgb & 0x0000FF) / 255
        self.init(calibratedRed: r, green: g, blue: b, alpha: 1)
    }
}

extension Notification.Name {
    static let kayuenCaptureSelection = Notification.Name("kayuen.captureSelection")
}
