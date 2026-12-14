import AppKit
import SwiftUI

enum DocumentViewMode: String, CaseIterable, Identifiable {
    case editorOnly
    case sideBySide
    case previewOnly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .editorOnly: "Edit"
        case .sideBySide: "Split"
        case .previewOnly: "Preview"
        }
    }

    var accessibilityTitle: String {
        switch self {
        case .editorOnly: "Editor Only"
        case .sideBySide: "Side by Side"
        case .previewOnly: "Preview Only"
        }
    }

    var symbol: String {
        switch self {
        case .editorOnly: "pencil.line"
        case .sideBySide: "rectangle.split.2x1"
        case .previewOnly: "doc.text.magnifyingglass"
        }
    }
}

enum DocumentZoom {
    static let defaultValue: Double = 1.0
    static let presets: [Double] = [0.75, 1.0, 1.25, 1.5]

    static func label(for zoom: Double) -> String {
        "\(Int((zoom * 100).rounded()))%"
    }

    static func stepDown(from zoom: Double) -> Double {
        presets.last(where: { $0 < zoom - 0.001 }) ?? presets.first ?? defaultValue
    }

    static func stepUp(from zoom: Double) -> Double {
        presets.first(where: { $0 > zoom + 0.001 }) ?? presets.last ?? defaultValue
    }
}

@MainActor
func renameCurrentDocument(in window: NSWindow? = nil) {
    let targetWindow = window ?? NSApp.keyWindow
    if let document = targetWindow?.windowController?.document as? NSDocument {
        document.rename(nil)
    } else {
        NSApp.sendAction(#selector(NSDocument.rename(_:)), to: nil, from: nil)
    }
}

@MainActor
func currentDocumentFilename(fallback: String, in window: NSWindow? = nil) -> String {
    let targetWindow = window ?? NSApp.keyWindow
    if let url = (targetWindow?.windowController?.document as? NSDocument)?.fileURL {
        let name = url.deletingPathExtension().lastPathComponent
        if !name.isEmpty { return name }
    }
    return fallback.isEmpty ? "Untitled" : fallback
}

struct DocumentCommandBar: View {
    @Binding var viewMode: DocumentViewMode
    @Binding var zoom: Double
    @Binding var showOutline: Bool
    let onInsertHeading: (Int) -> Void
    let onInsertItem: (MarkdownInsertion.Item) -> Void
    let onInsertTable: (Int, Int) -> Void
    let onExportPDF: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var showInsertPopoverState = SwiftUI.State<Bool>(wrappedValue: false)

    var body: some View {
        Group {
            if #available(macOS 26.0, *) {
                GlassEffectContainer(spacing: 12) {
                    barContent
                }
            } else {
                barContent
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 11)
    }

    private var barContent: some View {
        HStack(spacing: 10) {
            outlineButton
            insertButton
            Spacer(minLength: 8)
            viewModeCapsule
            Spacer(minLength: 8)
            zoomCapsule
            exportPDFButton
        }
    }

    private var insertButton: some View {
        let isPreviewOnly = viewMode == .previewOnly
        return Button {
            showInsertPopoverState.wrappedValue.toggle()
        } label: {
            Label("Insert", systemImage: "plus.circle")
                .font(.system(size: 13, weight: showInsertPopoverState.wrappedValue ? .semibold : .medium))
                .foregroundStyle(
                    isPreviewOnly
                        ? Color.primary.opacity(0.35)
                        : (showInsertPopoverState.wrappedValue ? Color.blue : Color.primary.opacity(0.85))
                )
                .padding(.horizontal, 13)
                .frame(height: 38)
        }
        .buttonStyle(LiquidGlassPillButtonStyle(isSelected: showInsertPopoverState.wrappedValue))
        .disabled(isPreviewOnly)
        .help(isPreviewOnly ? "Switch to Edit or Split to insert Markdown" : "Insert Markdown")
        .accessibilityLabel("Insert Markdown")
        .popover(isPresented: showInsertPopoverState.projectedValue, arrowEdge: .bottom) {
            InsertMenuPopover(
                onInsertHeading: { level in
                    showInsertPopoverState.wrappedValue = false
                    onInsertHeading(level)
                },
                onInsertItem: { item in
                    showInsertPopoverState.wrappedValue = false
                    onInsertItem(item)
                },
                onInsertTable: { columns, bodyRows in
                    showInsertPopoverState.wrappedValue = false
                    onInsertTable(columns, bodyRows)
                }
            )
        }
    }

    private var outlineButton: some View {
        Button {
            withMotion { showOutline.toggle() }
        } label: {
            Label("Outline", systemImage: "sidebar.left")
                .font(.system(size: 13, weight: showOutline ? .semibold : .medium))
                .foregroundStyle(showOutline ? Color.blue : Color.primary.opacity(0.85))
                .padding(.horizontal, 14)
                .frame(height: 42)
        }
        .buttonStyle(LiquidGlassPillButtonStyle(isSelected: showOutline))
        .help(showOutline ? "Hide Outline" : "Show Outline")
        .accessibilityLabel(showOutline ? "Hide Outline" : "Show Outline")
        .accessibilityAddTraits(showOutline ? .isSelected : [])
    }

    private var viewModeCapsule: some View {
        HStack(spacing: 4) {
            ForEach(DocumentViewMode.allCases) { mode in
                let isActive = viewMode == mode
                Button {
                    withMotion { viewMode = mode }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: mode.symbol)
                            .font(.system(size: 12.5, weight: isActive ? .semibold : .medium))
                        Text(mode.title)
                            .font(.system(size: 13, weight: isActive ? .semibold : .medium))
                    }
                    .foregroundStyle(isActive ? Color.blue : Color.primary.opacity(0.78))
                    .padding(.horizontal, 13)
                    .frame(height: 32)
                    .background(
                        Capsule()
                            .fill(isActive ? Color.blue.opacity(0.14) : Color.clear)
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(InteractiveSegmentButtonStyle())
                .help(mode.accessibilityTitle)
                .accessibilityLabel(mode.accessibilityTitle)
                .accessibilityAddTraits(isActive ? .isSelected : [])
            }
        }
        .padding(3)
        .frame(height: 42)
        .modifier(GlassCapsuleSurface())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("View Mode")
    }

    private var zoomCapsule: some View {
        HStack(spacing: 2) {
            Button {
                withMotion { zoom = DocumentZoom.stepDown(from: zoom) }
            } label: {
                Text("−")
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary)
                    .frame(width: 30, height: 32)
                    .contentShape(Capsule())
            }
            .buttonStyle(InteractiveSegmentButtonStyle())
            .disabled(zoom <= (DocumentZoom.presets.first ?? 0.75) + 0.001)
            .help("Zoom Out")
            .accessibilityLabel("Zoom Out")

            Menu {
                ForEach(DocumentZoom.presets, id: \.self) { preset in
                    Button {
                        withMotion { zoom = preset }
                    } label: {
                        if abs(zoom - preset) < 0.001 {
                            Label(DocumentZoom.label(for: preset), systemImage: "checkmark")
                        } else {
                            Text(DocumentZoom.label(for: preset))
                        }
                    }
                }
                Divider()
                Button("Reset Zoom") {
                    withMotion { zoom = DocumentZoom.defaultValue }
                }
                .disabled(abs(zoom - DocumentZoom.defaultValue) < 0.001)
            } label: {
                Text(DocumentZoom.label(for: zoom))
                    .font(.system(size: 13, weight: .medium).monospacedDigit())
                    .foregroundStyle(Color.primary.opacity(0.88))
                    .frame(minWidth: 48, minHeight: 32)
                    .contentShape(Capsule())
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Zoom Level")
            .accessibilityLabel("Zoom \(DocumentZoom.label(for: zoom))")

            Button {
                withMotion { zoom = DocumentZoom.stepUp(from: zoom) }
            } label: {
                Text("+")
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary)
                    .frame(width: 30, height: 32)
                    .contentShape(Capsule())
            }
            .buttonStyle(InteractiveSegmentButtonStyle())
            .disabled(zoom >= (DocumentZoom.presets.last ?? 1.5) - 0.001)
            .help("Zoom In")
            .accessibilityLabel("Zoom In")
        }
        .padding(.horizontal, 4)
        .frame(height: 42)
        .modifier(GlassCapsuleSurface())
    }

    private var exportPDFButton: some View {
        Button(action: onExportPDF) {
            Label("Export PDF", systemImage: "arrow.down.doc")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color(red: 0.07, green: 0.33, blue: 0.72))
                .padding(.horizontal, 16)
                .frame(height: 42)
        }
        .buttonStyle(LiquidGlassPillButtonStyle(isSelected: false, tint: Color.blue.opacity(0.14)))
        .help("Export PDF")
        .accessibilityLabel("Export PDF")
    }

    private func withMotion(_ updates: () -> Void) {
        if reduceMotion {
            updates()
        } else {
            withAnimation(.snappy(duration: 0.2), updates)
        }
    }
}

private struct GlassCapsuleSurface: ViewModifier {
    var tint: Color?
    private let outline = LinearGradient(
        colors: [.white.opacity(0.96), Color(red: 0.67, green: 0.76, blue: 0.89).opacity(0.62)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    func body(content: Content) -> some View {
        material(content)
            .overlay { Capsule().strokeBorder(outline, lineWidth: 1).allowsHitTesting(false) }
    }

    @ViewBuilder
    private func material(_ content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content
                .background(tint ?? .white.opacity(0.36), in: Capsule())
                .glassEffect(.regular.interactive(), in: Capsule())
        } else {
            content
                .background(tint ?? .clear, in: Capsule())
                .background(.regularMaterial, in: Capsule())
        }
    }
}

private struct LiquidGlassPillButtonStyle: ButtonStyle {
    let isSelected: Bool
    var tint: Color?
    private var isHoveredState = SwiftUI.State<Bool>(wrappedValue: false)

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(GlassCapsuleSurface(tint: tint))
            .overlay {
                Capsule()
                    .fill(isSelected ? Color.blue.opacity(0.10) : (isHoveredState.wrappedValue ? Color.primary.opacity(0.05) : Color.clear))
                    .allowsHitTesting(false)
            }
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .onHover { hovering in
                isHoveredState.wrappedValue = hovering
            }
            .contentShape(Capsule())
    }
}

private struct InsertMenuPopover: View {
    let onInsertHeading: (Int) -> Void
    let onInsertItem: (MarkdownInsertion.Item) -> Void
    let onInsertTable: (Int, Int) -> Void

    private var showTableGridState = SwiftUI.State<Bool>(wrappedValue: false)

    var body: some View {
        if showTableGridState.wrappedValue {
            TableGridPickerView(
                onBack: { showTableGridState.wrappedValue = false },
                onSelect: onInsertTable
            )
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("Heading")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)

                HStack(spacing: 4) {
                    ForEach(1...6, id: \.self) { level in
                        Button {
                            onInsertHeading(level)
                        } label: {
                            Text("H\(level)")
                                .font(.system(size: 12, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 26)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color.primary.opacity(0.05))
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Heading \(level)")
                    }
                }
                .padding(.horizontal, 4)

                Divider()
                    .padding(.vertical, 2)

                Button {
                    showTableGridState.wrappedValue = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "tablecells")
                            .frame(width: 16)
                            .foregroundStyle(Color.blue)
                        Text("Table…")
                            .font(.system(size: 13))
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 28)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PopoverRowButtonStyle())

                Divider()
                    .padding(.vertical, 2)

                insertRow("Bullet List", symbol: "list.bullet", item: .bulletList)
                insertRow("Numbered List", symbol: "list.number", item: .numberedList)
                insertRow("Checklist", symbol: "checklist", item: .taskList)
                insertRow("Quote", symbol: "text.quote", item: .quote)

                Divider()
                    .padding(.vertical, 2)

                insertRow("Code Block", symbol: "curlybraces", item: .codeBlock)
                insertRow("Link", symbol: "link", item: .link)
                insertRow("Divider", symbol: "minus", item: .divider)
                insertRow("Math Block", symbol: "function", item: .mathBlock)
            }
            .padding(10)
            .frame(width: 224)
        }
    }

    private func insertRow(_ title: String, symbol: String, item: MarkdownInsertion.Item) -> some View {
        Button {
            onInsertItem(item)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .frame(width: 16)
                    .foregroundStyle(Color.primary.opacity(0.75))
                Text(title)
                    .font(.system(size: 13))
                Spacer()
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(PopoverRowButtonStyle())
    }
}

private struct PopoverRowButtonStyle: ButtonStyle {
    private var isHoveredState = SwiftUI.State<Bool>(wrappedValue: false)

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        configuration.isPressed
                            ? Color.blue.opacity(0.16)
                            : (isHoveredState.wrappedValue ? Color.primary.opacity(0.06) : Color.clear)
                    )
            )
            .onHover { hovering in
                isHoveredState.wrappedValue = hovering
            }
    }
}

private struct TableGridPickerView: View {
    let maxColumns = 6
    let maxRows = 5
    let onBack: () -> Void
    let onSelect: (Int, Int) -> Void

    private var hoveredColumnsState = SwiftUI.State<Int>(wrappedValue: 3)
    private var hoveredRowsState = SwiftUI.State<Int>(wrappedValue: 2)

    var body: some View {
        let cols = hoveredColumnsState.wrappedValue
        let rows = hoveredRowsState.wrappedValue
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button(action: onBack) {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Insert")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(Color.blue)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back to Insert menu")

                Spacer()
                Text("\(cols) × \(rows)")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Color.blue)
            }

            VStack(spacing: 5) {
                ForEach(1...maxRows, id: \.self) { row in
                    HStack(spacing: 5) {
                        ForEach(1...maxColumns, id: \.self) { col in
                            let highlighted = col <= cols && row <= rows
                            Button {
                                onSelect(col, row)
                            } label: {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(highlighted ? Color.blue.opacity(0.22) : Color.primary.opacity(0.05))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                                            .strokeBorder(
                                                highlighted ? Color.blue.opacity(0.75) : Color.primary.opacity(0.14),
                                                lineWidth: highlighted ? 1.2 : 0.75
                                            )
                                    )
                                    .frame(width: 24, height: 20)
                            }
                            .buttonStyle(.plain)
                            .onHover { hovering in
                                if hovering {
                                    hoveredColumnsState.wrappedValue = col
                                    hoveredRowsState.wrappedValue = row
                                }
                            }
                            .accessibilityLabel("Insert \(col) by \(row) table")
                        }
                    }
                }
            }

            Text("\(cols) columns, \(rows) data rows")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(width: 200)
    }
}

private struct InteractiveSegmentButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    private var isHoveredState = SwiftUI.State<Bool>(wrappedValue: false)

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                Capsule()
                    .fill(isHoveredState.wrappedValue ? Color.primary.opacity(0.05) : Color.clear)
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .opacity(isEnabled ? (configuration.isPressed ? 0.78 : 1.0) : 0.35)
            .onHover { hovering in
                isHoveredState.wrappedValue = hovering
            }
    }
}
