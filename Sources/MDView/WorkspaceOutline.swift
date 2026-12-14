import SwiftUI

struct WorkspaceHeading: Identifiable, Equatable {
    let line: Int
    let level: Int
    let title: String
    var id: Int { line }

    static func headings(in markdown: String) -> [Self] {
        let lines = markdown.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        var headings: [Self] = []
        var fence: (marker: Character, length: Int)?
        var paragraph: (line: Int, title: String)?

        for (index, raw) in lines.enumerated() {
            let indent = raw.prefix(while: { $0 == " " }).count
            let line = raw.trimmingCharacters(in: .whitespaces)
            if indent <= 3, let marker = line.first, marker == "`" || marker == "~" {
                let length = line.prefix(while: { $0 == marker }).count
                if length >= 3 {
                    if let open = fence {
                        if marker == open.marker, length >= open.length,
                           line.dropFirst(length).trimmingCharacters(in: .whitespaces).isEmpty {
                            fence = nil
                        }
                    } else {
                        fence = (marker, length)
                        paragraph = nil
                    }
                    continue
                }
            }
            guard fence == nil, indent <= 3, !raw.hasPrefix("\t"), !line.isEmpty else {
                paragraph = nil
                continue
            }

            let hashes = line.prefix(while: { $0 == "#" }).count
            let afterHashes = line.dropFirst(hashes)
            if (1...6).contains(hashes), afterHashes.first?.isWhitespace == true {
                let title = afterHashes.trimmingCharacters(in: .whitespaces)
                    .replacingOccurrences(of: #"\s+#+$"#, with: "", options: .regularExpression)
                headings.append(Self(line: index, level: hashes, title: title))
                paragraph = nil
            } else if let preceding = paragraph,
                      let marker = line.first, marker == "=" || marker == "-",
                      line.allSatisfy({ $0 == marker }) {
                headings.append(Self(line: preceding.line, level: marker == "=" ? 1 : 2, title: preceding.title))
                paragraph = nil
            } else if line.range(of: #"^(?:>|[-*+]\s|[0-9]+[.)]\s|#{1,6}$|[-*_]{3,}$)"#, options: .regularExpression) != nil {
                paragraph = nil
            } else {
                paragraph = (index, line)
            }
        }
        return headings
    }
}

struct WorkspaceOutlinePanel: View {
    let markdown: String
    let onSelect: (Int) -> Void
    private var activeLine = SwiftUI.State<Int?>(wrappedValue: nil)

    var body: some View {
        let headings = WorkspaceHeading.headings(in: markdown)
        VStack(alignment: .leading, spacing: 12) {
            Label("Outline", systemImage: "list.bullet.indent")
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 16)
                .padding(.top, 18)

            if headings.isEmpty {
                Text("Add a heading to navigate the document here.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(headings) { heading in
                            headingButton(heading)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 12)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(red: 0.966, green: 0.973, blue: 0.984))
    }

    private func headingButton(_ heading: WorkspaceHeading) -> some View {
        let selected = activeLine.wrappedValue == heading.line
        return Button {
            activeLine.wrappedValue = heading.line
            onSelect(heading.line)
        } label: {
            Text(heading.title)
                .font(.system(size: 12, weight: heading.level == 1 ? .semibold : .regular))
                .lineLimit(2)
                .padding(.leading, CGFloat(min(heading.level - 1, 4)) * 9)
                .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                .padding(.horizontal, 8)
                .foregroundStyle(selected ? Color.accentColor : .primary)
                .background(selected ? Color.accentColor.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(heading.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
