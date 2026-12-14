import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Markdown UTType & Document

extension UTType {
    static let markdownDocument: UTType =
        UTType("net.daringfireball.markdown")
        ?? UTType(filenameExtension: "md", conformingTo: .plainText)
        ?? .plainText
}

struct MarkdownDocument: FileDocument {
    var text: String

    static var readableContentTypes: [UTType] {
        [.markdownDocument, .plainText]
    }

    static var writableContentTypes: [UTType] {
        [.markdownDocument]
    }

    init(text: String = "") {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        if let utf8 = String(data: data, encoding: .utf8) {
            self.text = utf8
        } else if let fallback = String(data: data, encoding: .macOSRoman) {
            self.text = fallback
        } else {
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

// MARK: - App Definition

struct MDViewApp: App {
    @StateObject private var updates = MarkdownUpdateController()

    var body: some Scene {
        DocumentGroup(newDocument: MarkdownDocument()) { file in
            let filename = file.fileURL?.deletingPathExtension().lastPathComponent ?? "Untitled"
            MarkdownEditorView(document: file.$document, filename: filename)
        }
        .defaultSize(width: 1340, height: 840)
        .commands {
            CommandGroup(after: .appInfo) {
                Button(updates.activity ?? "Check for Updates…") { updates.check() }
                    .disabled(updates.activity != nil)
            }
            MarkdownFormattingCommands()
        }
    }
}

// MARK: - Split Editor & Live Preview

struct MarkdownEditorView: View {
    @Binding var document: MarkdownDocument
    let filename: String
    @StateObject private var selection = MarkdownSelection()
    private var viewModeState = SwiftUI.State<DocumentViewMode>(wrappedValue: .sideBySide)
    private var zoomState = SwiftUI.State<Double>(wrappedValue: DocumentZoom.defaultValue)
    private var showOutlineState = SwiftUI.State<Bool>(wrappedValue: false)
    private var revealState = SwiftUI.State<SourceReveal?>(wrappedValue: nil)

    init(document: Binding<MarkdownDocument>, filename: String = "Untitled") {
        _document = document
        self.filename = filename
    }

    var body: some View {
        VStack(spacing: 0) {
            DocumentCommandBar(
                viewMode: viewModeState.projectedValue,
                zoom: zoomState.projectedValue,
                showOutline: showOutlineState.projectedValue,
                onInsertHeading: { level in
                    withSourceEditor { MarkdownInsertion.applyHeading(level, in: $0) }
                },
                onInsertItem: { item in
                    withSourceEditor { MarkdownInsertion.apply(item, in: $0) }
                },
                onInsertTable: { columns, bodyRows in
                    withSourceEditor { MarkdownTable.insert(columns: columns, bodyRows: bodyRows, in: $0) }
                },
                onExportPDF: {
                    let window = NSApp.keyWindow
                    MarkdownPDFExport.present(
                        markdown: document.text,
                        filename: currentDocumentFilename(fallback: filename, in: window),
                        window: window
                    )
                }
            )
            .background(
                LinearGradient(
                    colors: [
                        Color(red: 0.92, green: 0.96, blue: 1.0),
                        Color(red: 0.96, green: 0.98, blue: 1.0),
                        Color.white
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

            Divider()

            HStack(spacing: 0) {
                if showOutlineState.wrappedValue {
                    WorkspaceOutlinePanel(markdown: document.text) { line in
                        if viewModeState.wrappedValue == .previewOnly {
                            viewModeState.wrappedValue = .sideBySide
                        }
                        revealState.wrappedValue = SourceReveal(lines: line..<(line + 1))
                    }
                    .frame(width: 216)

                    Divider()
                }

                Group {
                    switch viewModeState.wrappedValue {
                    case .editorOnly:
                        editorPane
                    case .sideBySide:
                        HSplitView {
                            editorPane
                            previewPane
                        }
                    case .previewOnly:
                        previewPane
                    }
                }
            }
        }
        .frame(minWidth: 840, minHeight: 480)
        .preferredColorScheme(.light)
        .toolbarTitleMenu {
            Button("Rename…") {
                renameCurrentDocument()
            }
        }
        .onChange(of: viewModeState.wrappedValue) { _, newMode in
            if newMode == .previewOnly {
                selection.hide()
            }
        }
        .onAppear {
            NSApp.appearance = NSAppearance(named: .aqua)
        }
    }

    private func withSourceEditor(_ edit: (NSTextView) -> Void) {
        guard viewModeState.wrappedValue != .previewOnly, let editor = selection.editor else { return }
        editor.window?.makeFirstResponder(editor)
        edit(editor)
        selection.suppressedRange = editor.selectedRange()
        selection.hide()
    }

    private var editorPane: some View {
        MarkdownSourceEditor(
            text: $document.text,
            reveal: revealState.wrappedValue,
            selection: selection,
            zoom: zoomState.wrappedValue
        )
        .overlay {
            FloatingSelectionOverlay(selection: selection)
        }
        .frame(minWidth: 300, idealWidth: 540, maxWidth: .infinity, maxHeight: .infinity)
    }

    private var previewPane: some View {
        LiveMarkdownPreview(
            markdown: document.text,
            zoom: zoomState.wrappedValue,
            onRevealSource: { lines in
                if viewModeState.wrappedValue == .previewOnly {
                    viewModeState.wrappedValue = .sideBySide
                }
                revealState.wrappedValue = SourceReveal(lines: lines)
            }
        )
        .frame(minWidth: 300, idealWidth: 540, maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Entry Point

MDViewApp.main()
