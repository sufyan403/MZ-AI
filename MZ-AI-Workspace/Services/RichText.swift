//
//  RichText.swift
//  MZ-AI-Workspace
//
//  The note document model, Apple Notes style: paragraph styles (Title,
//  Heading, Subheading, Body, Monospaced, Quote), lists (bulleted, dashed,
//  numbered, checklist) with indent levels, inline formatting, links and
//  attachments — stored as an archived NSAttributedString, and converted to
//  and from Markdown for search, export and older notes.
//

import AppKit

// MARK: - Styles

enum BlockStyle: String, CaseIterable, Identifiable {
    case title, heading, subheading, body, mono, quote

    var id: String { rawValue }

    var label: String {
        switch self {
        case .title: "Title"
        case .heading: "Heading"
        case .subheading: "Subheading"
        case .body: "Body"
        case .mono: "Monospaced"
        case .quote: "Block Quote"
        }
    }

    var shortcut: String {
        switch self {
        case .title: "⇧⌘T"
        case .heading: "⇧⌘H"
        case .subheading: "⇧⌘J"
        case .body: "⇧⌘B"
        case .mono: "⇧⌘M"
        case .quote: "⌘'"
        }
    }

    var font: NSFont {
        switch self {
        case .title: .systemFont(ofSize: 26, weight: .bold)
        case .heading: .systemFont(ofSize: 20, weight: .bold)
        case .subheading: .systemFont(ofSize: 16, weight: .semibold)
        case .body: .systemFont(ofSize: 14.5)
        case .mono: .monospacedSystemFont(ofSize: 13.5, weight: .regular)
        case .quote: .systemFont(ofSize: 14.5)
        }
    }

    /// Lists and inline traits only make sense on body-like text.
    var allowsLists: Bool { self == .body }
}

enum ListKind: String, CaseIterable, Identifiable {
    case bullet, dash, number, check

    var id: String { rawValue }

    var label: String {
        switch self {
        case .bullet: "Bulleted List"
        case .dash: "Dashed List"
        case .number: "Numbered List"
        case .check: "Checklist"
        }
    }

    var shortcut: String {
        switch self {
        case .bullet: "⇧⌘7"
        case .dash: "⇧⌘8"
        case .number: "⇧⌘9"
        case .check: "⇧⌘L"
        }
    }

    var systemImage: String {
        switch self {
        case .bullet: "list.bullet"
        case .dash: "list.dash"
        case .number: "list.number"
        case .check: "checklist"
        }
    }
}

extension NSAttributedString.Key {
    /// Paragraph style name (BlockStyle raw value), on every character of the paragraph.
    static let museBlock = NSAttributedString.Key("museBlock")
    /// List kind (ListKind raw value), on every character of a list paragraph.
    static let museList = NSAttributedString.Key("museList")
    /// Indent level (Int), on every character of the paragraph.
    static let museIndent = NSAttributedString.Key("museIndent")
    /// Marks the list marker run ("•\t", "1.\t", checkbox + tab).
    static let museMarker = NSAttributedString.Key("museMarker")
    /// Checklist state (Bool), on the marker run.
    static let museChecked = NSAttributedString.Key("museChecked")
}

// MARK: - Checkbox

/// The round checkbox drawn for checklist items. Clicking it toggles the item.
@objc(MuseCheckboxCell)
final class CheckboxCell: NSTextAttachmentCell {
    var isChecked = false

    convenience init(checked: Bool) {
        self.init()
        isChecked = checked
    }

    nonisolated override func cellSize() -> NSSize { NSSize(width: 17, height: 17) }

    nonisolated override func cellBaselineOffset() -> NSPoint { NSPoint(x: 0, y: -3.5) }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView?) {
        let rect = cellFrame.insetBy(dx: 1.25, dy: 1.25)
        let circle = NSBezierPath(ovalIn: rect)
        if isChecked {
            RichText.accent.setFill()
            circle.fill()
            let check = NSBezierPath()
            check.lineWidth = 1.8
            check.lineCapStyle = .round
            check.lineJoinStyle = .round
            // Flipped text views draw top-down.
            let flipped = controlView?.isFlipped ?? true
            func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
                NSPoint(x: rect.minX + rect.width * x, y: flipped ? rect.minY + rect.height * y : rect.maxY - rect.height * y)
            }
            check.move(to: p(0.28, 0.52))
            check.line(to: p(0.44, 0.68))
            check.line(to: p(0.73, 0.34))
            NSColor.white.setStroke()
            check.stroke()
        } else {
            circle.lineWidth = 1.3
            NSColor.tertiaryLabelColor.setStroke()
            circle.stroke()
        }
    }

    override func wantsToTrackMouse() -> Bool { false }
}

// MARK: - Document helpers

@MainActor
enum RichText {

    /// Tint for checkboxes — set from the app accent.
    static var accent: NSColor = .controlAccentColor
    static let indentStep: CGFloat = 26
    static let maxImageWidth: CGFloat = 520

    // MARK: Attributes

    static func paragraphStyle(block: BlockStyle, list: ListKind?, indent: Int) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        let base = CGFloat(indent) * indentStep + (block == .quote ? 16 : 0)
        style.firstLineHeadIndent = base
        style.headIndent = base
        if list != nil {
            style.headIndent = base + indentStep
            style.tabStops = [NSTextTab(textAlignment: .left, location: base + indentStep)]
        }
        style.defaultTabInterval = indentStep
        switch block {
        case .title:
            style.lineSpacing = 2
            style.paragraphSpacing = 10
        case .heading:
            style.paragraphSpacingBefore = 8
            style.paragraphSpacing = 6
        case .subheading:
            style.paragraphSpacingBefore = 4
            style.paragraphSpacing = 4
        case .mono:
            style.lineSpacing = 2
            style.paragraphSpacing = 2
        case .body, .quote:
            style.lineSpacing = 4
            style.paragraphSpacing = list == nil ? 7 : 3
        }
        return style
    }

    static func color(for block: BlockStyle) -> NSColor {
        block == .quote ? .secondaryLabelColor : .labelColor
    }

    /// Everything a paragraph's characters carry.
    static func attributes(block: BlockStyle, list: ListKind? = nil, indent: Int = 0) -> [NSAttributedString.Key: Any] {
        var attributes: [NSAttributedString.Key: Any] = [
            .font: block.font,
            .foregroundColor: color(for: block),
            .paragraphStyle: paragraphStyle(block: block, list: list, indent: indent),
            .museBlock: block.rawValue,
            .museIndent: indent
        ]
        if let list { attributes[.museList] = list.rawValue }
        return attributes
    }

    static func markerText(_ kind: ListKind, number: Int) -> String {
        switch kind {
        case .bullet: "•\t"
        case .dash: "–\t"
        case .number: "\(number).\t"
        case .check: "\u{FFFC}\t"
        }
    }

    static func marker(_ kind: ListKind, number: Int = 1, checked: Bool = false, indent: Int) -> NSAttributedString {
        var attributes = self.attributes(block: .body, list: kind, indent: indent)
        attributes[.museMarker] = true
        if kind == .number {
            attributes[.font] = NSFont.monospacedDigitSystemFont(ofSize: 14.5, weight: .regular)
        }
        if kind == .check {
            attributes[.museChecked] = checked
            let attachment = NSTextAttachment()
            attachment.attachmentCell = CheckboxCell(checked: checked)
            let result = NSMutableAttributedString(attachment: attachment)
            result.addAttributes(attributes, range: NSRange(location: 0, length: result.length))
            result.append(NSAttributedString(string: "\t", attributes: attributes))
            return result
        }
        return NSAttributedString(string: markerText(kind, number: number), attributes: attributes)
    }

    // MARK: Archive

    static func archive(_ text: NSAttributedString) -> Data? {
        try? NSKeyedArchiver.archivedData(withRootObject: text, requiringSecureCoding: false)
    }

    static func unarchive(_ data: Data) -> NSMutableAttributedString? {
        guard let unarchiver = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        unarchiver.requiresSecureCoding = false
        defer { unarchiver.finishDecoding() }
        guard let text = unarchiver.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? NSAttributedString else { return nil }
        let result = NSMutableAttributedString(attributedString: text)
        refreshAttachments(in: result)
        return result
    }

    /// Re-creates checkbox cells and fits images to the column — after
    /// loading, pasting or dropping.
    static func refreshAttachments(in text: NSMutableAttributedString) {
        let whole = NSRange(location: 0, length: text.length)
        text.enumerateAttribute(.attachment, in: whole) { value, range, _ in
            guard let attachment = value as? NSTextAttachment else { return }
            if text.attribute(.museMarker, at: range.location, effectiveRange: nil) != nil {
                let checked = (text.attribute(.museChecked, at: range.location, effectiveRange: nil) as? Bool) ?? false
                if let cell = attachment.attachmentCell as? CheckboxCell {
                    cell.isChecked = checked
                } else {
                    attachment.attachmentCell = CheckboxCell(checked: checked)
                }
                return
            }
            fitImage(attachment)
        }
    }

    static func fitImage(_ attachment: NSTextAttachment) {
        guard let data = attachment.fileWrapper?.regularFileContents,
              let image = NSImage(data: data), image.size.width > 0
        else { return }
        let current = attachment.attachmentCell?.cellSize() ?? .zero
        let scale = min(1, maxImageWidth / image.size.width)
        let size = NSSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        guard abs(current.width - size.width) > 1 || abs(current.height - size.height) > 1 else { return }
        image.size = size
        attachment.attachmentCell = NSTextAttachmentCell(imageCell: image)
    }

    // MARK: Paragraphs

    struct Paragraph {
        var range: NSRange
        /// The paragraph without its marker and trailing newline.
        var content: NSAttributedString
        var markerLength: Int
        var block: BlockStyle
        var list: ListKind?
        var indent: Int
        var checked: Bool
    }

    static func paragraph(in text: NSAttributedString, at location: Int) -> Paragraph {
        let string = text.string as NSString
        let range = string.paragraphRange(for: NSRange(location: min(location, string.length), length: 0))
        return describe(text, range: range)
    }

    static func paragraphs(of text: NSAttributedString) -> [Paragraph] {
        let string = text.string as NSString
        var result: [Paragraph] = []
        var location = 0
        while location < string.length {
            let range = string.paragraphRange(for: NSRange(location: location, length: 0))
            result.append(describe(text, range: range))
            location = NSMaxRange(range)
        }
        return result
    }

    static func describe(_ text: NSAttributedString, range: NSRange) -> Paragraph {
        let string = text.string as NSString
        guard range.length > 0 || range.location < text.length else {
            return Paragraph(range: range, content: NSAttributedString(), markerLength: 0, block: .body, list: nil, indent: 0, checked: false)
        }
        let probe = min(range.location, max(text.length - 1, 0))
        let attributes = text.length > 0 ? text.attributes(at: probe, effectiveRange: nil) : [:]
        let block = (attributes[.museBlock] as? String).flatMap(BlockStyle.init(rawValue:)) ?? .body
        let list = (attributes[.museList] as? String).flatMap(ListKind.init(rawValue:))
        let indent = attributes[.museIndent] as? Int ?? 0

        var markerLength = 0
        while range.location + markerLength < NSMaxRange(range),
              text.attribute(.museMarker, at: range.location + markerLength, effectiveRange: nil) != nil {
            markerLength += 1
        }
        let checked = markerLength > 0 && (text.attribute(.museChecked, at: range.location, effectiveRange: nil) as? Bool ?? false)

        var contentRange = NSRange(location: range.location + markerLength, length: range.length - markerLength)
        if contentRange.length > 0, string.character(at: NSMaxRange(contentRange) - 1) == 10 /* \n */ {
            contentRange.length -= 1
        }
        return Paragraph(
            range: range,
            content: text.attributedSubstring(from: contentRange),
            markerLength: markerLength,
            block: block,
            list: markerLength > 0 ? list : nil,
            indent: indent,
            checked: checked
        )
    }

    // MARK: Building a document

    /// A new, empty note: the first line is a Title, like Apple Notes.
    static var newNoteTypingAttributes: [NSAttributedString.Key: Any] { attributes(block: .title) }

    /// The document for a note: its stored rich text, or one built from an
    /// older plain note (title, Markdown body, decision and steps).
    static func document(for note: Note) -> NSMutableAttributedString {
        if let data = note.richText, let text = unarchive(data) {
            return text
        }
        let result = NSMutableAttributedString()
        let isBlank = ["Untitled note", "New Note"].contains(note.title) && note.body.isEmpty && note.tasks.isEmpty
        let title = isBlank ? "" : note.title
        if !title.isEmpty {
            result.append(NSAttributedString(string: title + "\n", attributes: attributes(block: .title)))
        }
        if !note.body.isEmpty {
            result.append(fromMarkdown(note.body))
        }
        if let decision = note.decision {
            let quote = NSMutableAttributedString(string: "Decision: ", attributes: attributes(block: .quote))
            quote.addAttribute(.font, value: NSFont.systemFont(ofSize: 14.5, weight: .semibold), range: NSRange(location: 0, length: quote.length))
            quote.append(NSAttributedString(string: decision + "\n", attributes: attributes(block: .quote)))
            result.append(quote)
        }
        if !note.tasks.isEmpty {
            result.append(NSAttributedString(string: "Next steps\n", attributes: attributes(block: .heading)))
            for task in note.tasks {
                var text = task.text
                if let owner = task.owner { text += " — \(owner)" }
                if let due = task.due { text += ", \(due)" }
                result.append(marker(.check, checked: task.isDone, indent: 0))
                result.append(NSAttributedString(string: text + "\n", attributes: attributes(block: .body, list: .check)))
            }
        }
        // Drop the final newline so the caret doesn't sit on an empty line.
        if result.string.hasSuffix("\n") {
            result.deleteCharacters(in: NSRange(location: result.length - 1, length: 1))
        }
        return result
    }

    /// Markdown (as Muse and older notes write it) → rich paragraphs.
    static func fromMarkdown(_ markdown: String) -> NSAttributedString {
        let result = NSMutableAttributedString()
        var inCode = false
        var numbers: [Int: Int] = [:]
        for rawLine in markdown.components(separatedBy: "\n") {
            if rawLine.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                inCode.toggle()
                continue
            }
            if inCode {
                result.append(NSAttributedString(string: rawLine + "\n", attributes: attributes(block: .mono)))
                continue
            }
            let leading = rawLine.prefix { $0 == " " }.count
            let indent = min(leading / 2, 6)
            var line = String(rawLine.dropFirst(leading))
            var block: BlockStyle = .body
            var list: ListKind?
            var checked = false
            var number = 1

            if line.hasPrefix("### ") { block = .subheading; line.removeFirst(4) }
            else if line.hasPrefix("## ") { block = .subheading; line.removeFirst(3) }
            else if line.hasPrefix("# ") { block = .heading; line.removeFirst(2) }
            else if line.hasPrefix("> ") { block = .quote; line.removeFirst(2) }
            else if line.hasPrefix("- [ ] ") || line.hasPrefix("* [ ] ") { list = .check; line.removeFirst(6) }
            else if line.lowercased().hasPrefix("- [x] ") || line.lowercased().hasPrefix("* [x] ") { list = .check; checked = true; line.removeFirst(6) }
            else if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("• ") { list = .bullet; line.removeFirst(2) }
            else if line.hasPrefix("– ") { list = .dash; line.removeFirst(2) }
            else if let match = line.firstMatch(of: #/^(\d+)[.)]\s/#) {
                list = .number
                number = Int(match.1) ?? 1
                line.removeFirst(match.0.count)
            }

            if list == .number { numbers[indent] = number } else if list == nil { numbers.removeAll() }
            if let list {
                result.append(marker(list, number: number, checked: checked, indent: indent))
            }
            let paragraph = NSMutableAttributedString(attributedString: inline(line, block: block, list: list, indent: indent))
            paragraph.append(NSAttributedString(string: "\n", attributes: attributes(block: block, list: list, indent: indent)))
            result.append(paragraph)
        }
        return result
    }

    /// Inline Markdown (**bold**, _italic_, `code`, ~~strike~~, links) in a block.
    static func inline(_ text: String, block: BlockStyle, list: ListKind?, indent: Int) -> NSAttributedString {
        let base = attributes(block: block, list: list, indent: indent)
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        guard let parsed = try? AttributedString(markdown: text, options: options) else {
            return NSAttributedString(string: text, attributes: base)
        }
        let result = NSMutableAttributedString()
        for run in parsed.runs {
            var attributes = base
            let piece = String(parsed[run.range].characters)
            var font = block.font
            if let intent = run.inlinePresentationIntent {
                if intent.contains(.stronglyEmphasized) { font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask) }
                if intent.contains(.emphasized) { font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) }
                if intent.contains(.code) { font = .monospacedSystemFont(ofSize: font.pointSize - 1, weight: .regular) }
                if intent.contains(.strikethrough) { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
            }
            attributes[.font] = font
            if let link = run.link { attributes[.link] = link }
            result.append(NSAttributedString(string: piece, attributes: attributes))
        }
        return result
    }

    // MARK: Reading a document back

    struct Summary {
        var title: String
        /// Markdown of everything after the title — what search and Muse read.
        var bodyMarkdown: String
        var snippet: String
        var tasks: [NoteTask]
    }

    static func summary(of text: NSAttributedString) -> Summary {
        let all = paragraphs(of: text)
        let titleIndex = all.firstIndex { !$0.content.string.trimmingCharacters(in: .whitespaces).isEmpty }
        let title = titleIndex.map { all[$0].content.string.trimmingCharacters(in: .whitespaces) } ?? ""
        let rest = titleIndex.map { Array(all[($0 + 1)...]) } ?? []
        let snippet = rest
            .map { $0.content.string.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0 != "\u{FFFC}" }
            .joined(separator: " ")
            .replacingOccurrences(of: "\u{FFFC}", with: "")
        let tasks = rest.filter { $0.list == .check }.map {
            NoteTask(text: $0.content.string.trimmingCharacters(in: .whitespaces), isDone: $0.checked)
        }
        return Summary(
            title: title.isEmpty ? "New Note" : String(title.prefix(120)),
            bodyMarkdown: markdown(of: rest),
            snippet: String(snippet.prefix(140)),
            tasks: tasks
        )
    }

    static func markdown(of text: NSAttributedString) -> String {
        markdown(of: paragraphs(of: text), firstIsTitle: true)
    }

    static func markdown(of paragraphs: [Paragraph], firstIsTitle: Bool = false) -> String {
        var lines: [String] = []
        var inCode = false
        var numbers: [Int: Int] = [:]
        for (index, paragraph) in paragraphs.enumerated() {
            if paragraph.block == .mono {
                if !inCode { lines.append("```"); inCode = true }
                lines.append(paragraph.content.string)
                continue
            } else if inCode {
                lines.append("```")
                inCode = false
            }
            let content = inlineMarkdown(paragraph.content)
            let pad = String(repeating: "  ", count: paragraph.indent)
            if let list = paragraph.list {
                switch list {
                case .bullet, .dash: lines.append(pad + "- " + content)
                case .check: lines.append(pad + (paragraph.checked ? "- [x] " : "- [ ] ") + content)
                case .number:
                    let next = (numbers[paragraph.indent] ?? 0) + 1
                    numbers[paragraph.indent] = next
                    lines.append(pad + "\(next). " + content)
                }
                continue
            }
            numbers.removeAll()
            switch paragraph.block {
            case .title: lines.append((firstIsTitle && index == 0 ? "# " : "## ") + content)
            case .heading: lines.append("## " + content)
            case .subheading: lines.append("### " + content)
            case .quote: lines.append("> " + content)
            case .body, .mono: lines.append(content)
            }
        }
        if inCode { lines.append("```") }
        return lines.joined(separator: "\n").trimmingCharacters(in: .newlines)
    }

    static func inlineMarkdown(_ text: NSAttributedString) -> String {
        var output = ""
        text.enumerateAttributes(in: NSRange(location: 0, length: text.length)) { attributes, range, _ in
            var piece = (text.string as NSString).substring(with: range)
            if let attachment = attributes[.attachment] as? NSTextAttachment {
                let name = attachment.fileWrapper?.preferredFilename ?? attachment.fileWrapper?.filename ?? "attachment"
                let isImage = attachment.fileWrapper?.regularFileContents.flatMap(NSImage.init(data:)) != nil
                output += isImage ? "![\(name)](\(name))" : "📎 \(name)"
                return
            }
            guard !piece.trimmingCharacters(in: .whitespaces).isEmpty else {
                output += piece
                return
            }
            let font = attributes[.font] as? NSFont
            let traits = font?.fontDescriptor.symbolicTraits ?? []
            if font?.isFixedPitch == true { piece = "`\(piece)`" }
            if traits.contains(.italic) { piece = "_\(piece)_" }
            if traits.contains(.bold), (font?.pointSize ?? 14) < 16 { piece = "**\(piece)**" }
            if attributes[.strikethroughStyle] != nil { piece = "~~\(piece)~~" }
            if let link = attributes[.link] {
                let url = (link as? URL)?.absoluteString ?? "\(link)"
                piece = "[\(piece)](\(url))"
            }
            output += piece
        }
        return output
    }
}
