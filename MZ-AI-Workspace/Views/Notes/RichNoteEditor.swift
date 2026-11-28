//
//  RichNoteEditor.swift
//  MZ-AI-Workspace
//
//  The note editor: an NSTextView that behaves like Apple Notes — styles,
//  lists that continue on Return and end on an empty item, Tab / ⇧Tab to
//  indent, clickable checklists, links, inline images and files, find,
//  spelling, undo, and the Notes keyboard shortcuts.
//

import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Link draft

/// What the link sheet edits.
struct LinkDraft: Identifiable {
    var id = UUID()
    var text: String
    var url: String
    /// True when the caret was in an existing link (the sheet offers Remove).
    var isEditing: Bool
}

// MARK: - Controller

/// What the toolbar talks to, and what it shows as active.
@MainActor
@Observable
final class RichTextController {
    @ObservationIgnored weak var textView: MuseTextView?

    private(set) var block: BlockStyle = .body
    private(set) var list: ListKind?
    private(set) var isBold = false
    private(set) var isItalic = false
    private(set) var isUnderline = false
    private(set) var isStrikethrough = false
    private(set) var hasSelection = false

    /// Asks the screen to show the link sheet (the editor can't present it).
    @ObservationIgnored var onRequestLink: (LinkDraft) -> Void = { _ in }

    func refresh() {
        guard let textView else { return }
        let state = textView.formattingState()
        if block != state.block { block = state.block }
        if list != state.list { list = state.list }
        if isBold != state.bold { isBold = state.bold }
        if isItalic != state.italic { isItalic = state.italic }
        if isUnderline != state.underline { isUnderline = state.underline }
        if isStrikethrough != state.strike { isStrikethrough = state.strike }
        let selected = textView.selectedRange().length > 0
        if hasSelection != selected { hasSelection = selected }
    }

    private func run(_ action: (MuseTextView) -> Void) {
        guard let textView else { return }
        textView.window?.makeFirstResponder(textView)
        action(textView)
        refresh()
    }

    func setBlock(_ style: BlockStyle) { run { $0.applyBlock(style) } }
    func toggleList(_ kind: ListKind) { run { $0.toggleList(kind) } }
    func indent(_ delta: Int) { run { $0.changeIndent(by: delta) } }
    func toggleBold() { run { $0.toggleTrait(.boldFontMask) } }
    func toggleItalic() { run { $0.toggleTrait(.italicFontMask) } }
    func toggleUnderline() { run { $0.toggleLineAttribute(.underlineStyle) } }
    func toggleStrikethrough() { run { $0.toggleLineAttribute(.strikethroughStyle) } }
    func setColor(_ color: NSColor?) { run { $0.applyColor(color, key: .foregroundColor) } }
    func setHighlight(_ color: NSColor?) { run { $0.applyColor(color, key: .backgroundColor) } }
    func toggleCheckedAtSelection() { run { $0.toggleChecksInSelection() } }
    func insertFiles(_ urls: [URL]) { run { $0.insertFiles(urls) } }
    func applyLink(text: String, url: URL) { run { $0.applyLink(text: text, url: url) } }
    func removeLink() { run { $0.removeLink() } }
    func cancelLink() { run { $0.pendingLinkRange = nil } }
    func requestLink() { textView?.requestLink() }
    func showFind() {
        run { view in
            let item = NSMenuItem()
            item.tag = NSTextFinder.Action.showFindInterface.rawValue
            view.performFindPanelAction(item)
        }
    }
    func focus() { run { _ in } }
}

// MARK: - Text view

final class MuseTextView: NSTextView {
    weak var controller: RichTextController?
    /// The range a link request was made for (an alert takes focus meanwhile).
    var pendingLinkRange: NSRange?

    // MARK: Shortcuts (Apple Notes)

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self else { return super.performKeyEquivalent(with: event) }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let key = event.characters(byApplyingModifiers: [])?.lowercased() ?? ""
        let command = flags.contains(.command)
        let shift = flags.contains(.shift)
        guard command, !flags.contains(.control), !flags.contains(.option) else { return super.performKeyEquivalent(with: event) }

        var handled = true
        switch (shift, key) {
        case (false, "b"): toggleTrait(.boldFontMask)
        case (false, "i"): toggleTrait(.italicFontMask)
        case (false, "u"): toggleLineAttribute(.underlineStyle)
        case (true, "x"): toggleLineAttribute(.strikethroughStyle)
        case (false, "k"): requestLink()
        case (true, "t"): applyBlock(.title)
        case (true, "h"): applyBlock(.heading)
        case (true, "j"): applyBlock(.subheading)
        case (true, "b"): applyBlock(.body)
        case (true, "m"): applyBlock(.mono)
        case (false, "'"): applyBlock(.quote)
        case (true, "l"): toggleList(.check)
        case (true, "u"): toggleChecksInSelection()
        case (true, "7"): toggleList(.bullet)
        case (true, "8"): toggleList(.dash)
        case (true, "9"): toggleList(.number)
        case (false, "]"): changeIndent(by: 1)
        case (false, "["): changeIndent(by: -1)
        default: handled = false
        }
        if handled {
            controller?.refresh()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    // MARK: Checkboxes

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let index = checkboxIndex(at: point) {
            toggleCheck(atMarker: index)
            return
        }
        super.mouseDown(with: event)
    }

    private func checkboxIndex(at point: NSPoint) -> Int? {
        guard let layoutManager, let textContainer, let storage = textStorage, storage.length > 0 else { return nil }
        let local = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        let glyph = layoutManager.glyphIndex(for: local, in: textContainer)
        let index = layoutManager.characterIndexForGlyph(at: glyph)
        for candidate in [index, index - 1] where candidate >= 0 && candidate < storage.length {
            guard storage.attribute(.attachment, at: candidate, effectiveRange: nil) is NSTextAttachment,
                  storage.attribute(.museMarker, at: candidate, effectiveRange: nil) != nil
            else { continue }
            let glyphRange = layoutManager.glyphRange(forCharacterRange: NSRange(location: candidate, length: 1), actualCharacterRange: nil)
            let rect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer).insetBy(dx: -4, dy: -4)
            if rect.contains(local) { return candidate }
        }
        return nil
    }

    func toggleCheck(atMarker index: Int) {
        guard let storage = textStorage else { return }
        let paragraph = RichText.paragraph(in: storage, at: index)
        guard paragraph.list == .check, paragraph.markerLength > 0 else { return }
        let range = NSRange(location: paragraph.range.location, length: paragraph.markerLength)
        guard shouldChangeText(in: range, replacementString: nil) else { return }
        storage.addAttribute(.museChecked, value: !paragraph.checked, range: range)
        (storage.attribute(.attachment, at: range.location, effectiveRange: nil) as? NSTextAttachment)
            .flatMap { $0.attachmentCell as? CheckboxCell }?.isChecked = !paragraph.checked
        didChangeText()
        layoutManager?.invalidateDisplay(forCharacterRange: paragraph.range)
    }

    func toggleChecksInSelection() {
        guard let storage = textStorage else { return }
        let checks = selectedParagraphs().filter { $0.list == .check }
        guard !checks.isEmpty else {
            toggleList(.check)
            return
        }
        let target = !checks.allSatisfy(\.checked)
        for paragraph in checks where paragraph.checked != target {
            let range = NSRange(location: paragraph.range.location, length: paragraph.markerLength)
            guard shouldChangeText(in: range, replacementString: nil) else { continue }
            storage.addAttribute(.museChecked, value: target, range: range)
            (storage.attribute(.attachment, at: range.location, effectiveRange: nil) as? NSTextAttachment)
                .flatMap { $0.attachmentCell as? CheckboxCell }?.isChecked = target
            didChangeText()
            layoutManager?.invalidateDisplay(forCharacterRange: paragraph.range)
        }
    }

    // MARK: State for the toolbar

    struct FormattingState {
        var block: BlockStyle
        var list: ListKind?
        var bold, italic, underline, strike: Bool
    }

    func formattingState() -> FormattingState {
        guard let storage = textStorage else {
            return FormattingState(block: .body, list: nil, bold: false, italic: false, underline: false, strike: false)
        }
        let selection = selectedRange()
        let paragraph = RichText.paragraph(in: storage, at: selection.location)
        var attributes = typingAttributes
        if selection.length > 0 {
            attributes = storage.attributes(at: selection.location, effectiveRange: nil)
        }
        let block = storage.length == 0 || paragraph.range.length == 0
            ? ((typingAttributes[.museBlock] as? String).flatMap(BlockStyle.init(rawValue:)) ?? .body)
            : paragraph.block
        let traits = (attributes[.font] as? NSFont)?.fontDescriptor.symbolicTraits ?? []
        let headingWeight = [.title, .heading, .subheading].contains(block)
        return FormattingState(
            block: block,
            list: paragraph.list,
            bold: traits.contains(.bold) && !headingWeight,
            italic: traits.contains(.italic),
            underline: (attributes[.underlineStyle] as? Int ?? 0) != 0,
            strike: (attributes[.strikethroughStyle] as? Int ?? 0) != 0
        )
    }

    // MARK: Paragraph helpers

    func selectedParagraphs() -> [RichText.Paragraph] {
        guard let storage = textStorage else { return [] }
        let string = storage.string as NSString
        let selection = selectedRange()
        let covered = string.paragraphRange(for: selection)
        var result: [RichText.Paragraph] = []
        var location = covered.location
        repeat {
            let range = string.paragraphRange(for: NSRange(location: min(location, string.length), length: 0))
            result.append(RichText.describe(storage, range: range))
            location = NSMaxRange(range)
        } while location < NSMaxRange(covered)
        return result
    }

    /// Rewrites one paragraph: marker, block, list, indent. Keeps its text and
    /// inline formatting (heading styles reset the font).
    private func rewrite(_ paragraph: RichText.Paragraph, block: BlockStyle, list: ListKind?, indent: Int, number: Int, checked: Bool) {
        guard let storage = textStorage else { return }
        // 1. Marker.
        let markerRange = NSRange(location: paragraph.range.location, length: paragraph.markerLength)
        let newMarker = list.map { RichText.marker($0, number: number, checked: checked, indent: indent) } ?? NSAttributedString()
        if paragraph.markerLength > 0 || newMarker.length > 0 {
            if shouldChangeText(in: markerRange, replacementString: newMarker.string) {
                storage.replaceCharacters(in: markerRange, with: newMarker)
                didChangeText()
            }
        }
        // 2. Paragraph attributes over the text that follows the marker.
        let string = storage.string as NSString
        let start = paragraph.range.location + newMarker.length
        let full = string.paragraphRange(for: NSRange(location: min(paragraph.range.location, string.length), length: 0))
        let textRange = NSRange(location: start, length: max(0, NSMaxRange(full) - start))
        let paragraphAttributes: [NSAttributedString.Key: Any] = [
            .paragraphStyle: RichText.paragraphStyle(block: block, list: list, indent: indent),
            .museBlock: block.rawValue,
            .museIndent: indent
        ]
        if textRange.length > 0, shouldChangeText(in: textRange, replacementString: nil) {
            storage.beginEditing()
            storage.addAttributes(paragraphAttributes, range: textRange)
            if let list { storage.addAttribute(.museList, value: list.rawValue, range: textRange) }
            else { storage.removeAttribute(.museList, range: textRange) }
            if block != paragraph.block {
                restyleFonts(in: textRange, to: block)
                storage.addAttribute(.foregroundColor, value: RichText.color(for: block), range: textRange)
            }
            storage.endEditing()
            didChangeText()
        }
        // An empty last line has no characters — style what gets typed next.
        if textRange.length == 0 {
            var typing = RichText.attributes(block: block, list: list, indent: indent)
            typing[.museMarker] = nil
            typingAttributes = typing
        }
    }

    /// Changes fonts to a block's, keeping bold / italic on body-like text.
    private func restyleFonts(in range: NSRange, to block: BlockStyle) {
        guard let storage = textStorage else { return }
        let keepTraits = block == .body || block == .quote
        storage.enumerateAttribute(.font, in: range) { value, run, _ in
            var font = block.font
            if keepTraits, let old = value as? NSFont {
                let traits = old.fontDescriptor.symbolicTraits
                if traits.contains(.bold), old.pointSize < 16 { font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask) }
                if traits.contains(.italic) { font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) }
            }
            storage.addAttribute(.font, value: font, range: run)
        }
    }

    /// The number a numbered item should get, continuing the list above.
    private func nextNumber(before location: Int, indent: Int) -> Int {
        guard let storage = textStorage, location > 0 else { return 1 }
        let previous = RichText.paragraph(in: storage, at: location - 1)
        guard previous.list == .number, previous.indent == indent else { return 1 }
        let marker = storage.attributedSubstring(from: NSRange(location: previous.range.location, length: previous.markerLength)).string
        return (Int(marker.prefix { $0.isNumber }) ?? 0) + 1
    }

    // MARK: Styles and lists

    func applyBlock(_ style: BlockStyle) {
        breakUndoCoalescing()
        let selection = selectedRange()
        for paragraph in selectedParagraphs().reversed() {
            let list = style.allowsLists ? paragraph.list : nil
            rewrite(paragraph, block: style, list: list, indent: list == nil && style != .body ? 0 : paragraph.indent, number: 1, checked: paragraph.checked)
        }
        setSelectedRange(NSRange(location: min(selection.location, textStorage?.length ?? 0), length: 0))
    }

    func toggleList(_ kind: ListKind) {
        breakUndoCoalescing()
        let paragraphs = selectedParagraphs()
        let removing = paragraphs.allSatisfy { $0.list == kind }
        let caret = selectedRange()
        var number = removing ? 1 : nextNumber(before: paragraphs.first?.range.location ?? 0, indent: paragraphs.first?.indent ?? 0)
        var numbers: [Int] = []
        for _ in paragraphs { numbers.append(number); number += 1 }
        var markerDelta = 0
        for (offset, paragraph) in paragraphs.enumerated().reversed() {
            let newList: ListKind? = removing ? nil : kind
            let oldLength = paragraph.markerLength
            rewrite(paragraph, block: .body, list: newList, indent: paragraph.indent, number: numbers[offset], checked: false)
            if offset == 0 {
                let newLength = newList.map { RichText.marker($0, number: numbers[offset], indent: paragraph.indent).length } ?? 0
                markerDelta = newLength - oldLength
            }
        }
        let location = max(0, min(caret.location + markerDelta, textStorage?.length ?? 0))
        setSelectedRange(NSRange(location: location, length: paragraphs.count == 1 ? 0 : caret.length))
    }

    func changeIndent(by delta: Int) {
        breakUndoCoalescing()
        for paragraph in selectedParagraphs().reversed() {
            let indent = min(max(paragraph.indent + delta, 0), 6)
            guard indent != paragraph.indent else { continue }
            let number = paragraph.list == .number ? nextNumber(before: paragraph.range.location, indent: indent) : 1
            rewrite(paragraph, block: paragraph.block, list: paragraph.list, indent: indent, number: number, checked: paragraph.checked)
        }
    }

    // MARK: Inline formatting

    func toggleTrait(_ trait: NSFontTraitMask) {
        guard let storage = textStorage else { return }
        let range = selectedRange()
        let manager = NSFontManager.shared
        if range.length == 0 {
            let font = typingAttributes[.font] as? NSFont ?? BlockStyle.body.font
            let has = manager.traits(of: font).contains(trait)
            typingAttributes[.font] = has ? manager.convert(font, toNotHaveTrait: trait) : manager.convert(font, toHaveTrait: trait)
            return
        }
        var all = true
        storage.enumerateAttribute(.font, in: range) { value, _, _ in
            if let font = value as? NSFont, !manager.traits(of: font).contains(trait) { all = false }
        }
        guard shouldChangeText(in: range, replacementString: nil) else { return }
        storage.beginEditing()
        storage.enumerateAttribute(.font, in: range) { value, run, _ in
            guard let font = value as? NSFont else { return }
            storage.addAttribute(.font, value: all ? manager.convert(font, toNotHaveTrait: trait) : manager.convert(font, toHaveTrait: trait), range: run)
        }
        storage.endEditing()
        didChangeText()
    }

    func toggleLineAttribute(_ key: NSAttributedString.Key) {
        guard let storage = textStorage else { return }
        let range = selectedRange()
        if range.length == 0 {
            let on = (typingAttributes[key] as? Int ?? 0) != 0
            typingAttributes[key] = on ? nil : NSUnderlineStyle.single.rawValue
            return
        }
        var all = true
        storage.enumerateAttribute(key, in: range) { value, _, _ in
            if (value as? Int ?? 0) == 0 { all = false }
        }
        guard shouldChangeText(in: range, replacementString: nil) else { return }
        if all { storage.removeAttribute(key, range: range) }
        else { storage.addAttribute(key, value: NSUnderlineStyle.single.rawValue, range: range) }
        didChangeText()
    }

    func applyColor(_ color: NSColor?, key: NSAttributedString.Key) {
        guard let storage = textStorage else { return }
        let range = selectedRange()
        if range.length == 0 {
            if let color { typingAttributes[key] = color } else {
                typingAttributes[key] = key == .foregroundColor ? NSColor.labelColor : nil
            }
            return
        }
        guard shouldChangeText(in: range, replacementString: nil) else { return }
        if let color {
            storage.addAttribute(key, value: color, range: range)
        } else if key == .foregroundColor {
            // Back to the paragraph's own colour.
            for paragraph in selectedParagraphs() {
                let overlap = NSIntersectionRange(paragraph.range, range)
                if overlap.length > 0 { storage.addAttribute(key, value: RichText.color(for: paragraph.block), range: overlap) }
            }
        } else {
            storage.removeAttribute(key, range: range)
        }
        didChangeText()
    }

    // MARK: Links and attachments

    /// Opens the link sheet for the selection — or, with the caret inside a
    /// link, for that whole link so it can be edited or removed.
    func requestLink() {
        guard let storage = textStorage else { return }
        var range = selectedRange()
        var existing: URL?
        let probe = range.length > 0 ? range.location : max(range.location - 1, 0)
        if storage.length > 0, probe < storage.length {
            var linkRange = NSRange()
            if let value = storage.attribute(.link, at: probe, longestEffectiveRange: &linkRange, in: NSRange(location: 0, length: storage.length)) {
                existing = value as? URL ?? (value as? String).flatMap(URL.init(string:))
                // Caret inside (or just after) a link, or a selection within one: edit the whole link.
                if NSLocationInRange(range.location, linkRange) || range.location == NSMaxRange(linkRange) {
                    if range.length == 0 || NSIntersectionRange(range, linkRange).length == range.length {
                        range = linkRange
                    }
                }
            }
        }
        // Don't carry a trailing newline into the link text.
        let text = (storage.string as NSString).substring(with: range)
        if text.hasSuffix("\n") { range.length -= 1 }
        pendingLinkRange = range
        controller?.onRequestLink(LinkDraft(
            text: (storage.string as NSString).substring(with: range),
            url: existing?.absoluteString ?? "",
            isEditing: existing != nil
        ))
    }

    /// Writes the link: renames the text if it changed, or inserts it at the caret.
    func applyLink(text: String, url: URL) {
        let range = pendingLinkRange ?? selectedRange()
        pendingLinkRange = nil
        guard let storage = textStorage, NSMaxRange(range) <= storage.length else { return }
        let current = (storage.string as NSString).substring(with: range)
        let label = text.isEmpty ? (current.isEmpty ? url.absoluteString : current) : text

        if range.length > 0 && label == current {
            guard shouldChangeText(in: range, replacementString: nil) else { return }
            storage.addAttribute(.link, value: url, range: range)
            didChangeText()
            setSelectedRange(NSRange(location: NSMaxRange(range), length: 0))
        } else {
            var attributes = range.length > 0 ? storage.attributes(at: range.location, effectiveRange: nil) : typingAttributes
            attributes[.museMarker] = nil
            attributes[.museChecked] = nil
            attributes[.attachment] = nil
            attributes[.link] = url
            insertText(NSAttributedString(string: label, attributes: attributes), replacementRange: range)
        }
        // Typing after the link is plain text again.
        typingAttributes[.link] = nil
        layoutManager?.invalidateDisplay(forCharacterRange: NSRange(location: range.location, length: (label as NSString).length))
    }

    func removeLink() {
        let range = pendingLinkRange ?? selectedRange()
        pendingLinkRange = nil
        guard let storage = textStorage, range.length > 0, NSMaxRange(range) <= storage.length,
              shouldChangeText(in: range, replacementString: nil)
        else { return }
        storage.removeAttribute(.link, range: range)
        didChangeText()
    }

    func insertFiles(_ urls: [URL]) {
        var pieces: [NSAttributedString] = []
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let wrapper = try? FileWrapper(url: url, options: .immediate) else { continue }
            wrapper.preferredFilename = url.lastPathComponent
            let attachment = NSTextAttachment(fileWrapper: wrapper)
            RichText.fitImage(attachment)
            let piece = NSMutableAttributedString(attachment: attachment)
            var attributes = typingAttributes
            attributes[.museMarker] = nil
            attributes[.link] = nil
            piece.addAttributes(attributes, range: NSRange(location: 0, length: piece.length))
            pieces.append(piece)
        }
        guard !pieces.isEmpty else { return }
        let joined = NSMutableAttributedString()
        for (index, piece) in pieces.enumerated() {
            if index > 0 { joined.append(NSAttributedString(string: "\n", attributes: typingAttributes)) }
            joined.append(piece)
        }
        insertText(joined, replacementRange: selectedRange())
    }

    /// Images pasted or dropped are fitted to the column.
    override func didChangeText() {
        super.didChangeText()
        if let storage = textStorage, storage.containsAttachments {
            storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
                guard let attachment = value as? NSTextAttachment,
                      storage.attribute(.museMarker, at: range.location, effectiveRange: nil) == nil,
                      (attachment.attachmentCell?.cellSize().width ?? 0) > RichText.maxImageWidth + 1
                else { return }
                RichText.fitImage(attachment)
                layoutManager?.invalidateLayout(forCharacterRange: range, actualCharacterRange: nil)
            }
        }
    }

    // MARK: Typing behaviour

    /// Return continues a list (or ends it on an empty item); after a heading
    /// the next line is Body. Tab / ⇧Tab indent list items. Backspace right
    /// after a marker removes the marker.
    func handle(_ selector: Selector) -> Bool {
        guard let storage = textStorage else { return false }
        let selection = selectedRange()
        let paragraph = RichText.paragraph(in: storage, at: selection.location)

        switch selector {
        case #selector(insertNewline(_:)):
            if let list = paragraph.list {
                if paragraph.content.string.trimmingCharacters(in: .whitespaces).isEmpty {
                    // Empty item: leave the list, like Notes.
                    rewrite(paragraph, block: .body, list: nil, indent: 0, number: 1, checked: false)
                    setSelectedRange(NSRange(location: paragraph.range.location, length: 0))
                    return true
                }
                let ownNumber = list == .number
                    ? (Int(storage.attributedSubstring(from: NSRange(location: paragraph.range.location, length: paragraph.markerLength)).string.prefix { $0.isNumber }) ?? 0) + 1
                    : 1
                let insertion = NSMutableAttributedString(string: "\n", attributes: RichText.attributes(block: .body, list: list, indent: paragraph.indent))
                insertion.append(RichText.marker(list, number: ownNumber, checked: false, indent: paragraph.indent))
                insertText(insertion, replacementRange: selection)
                var typing = RichText.attributes(block: .body, list: list, indent: paragraph.indent)
                typing[.museMarker] = nil
                typingAttributes = typing
                return true
            }
            if [.title, .heading, .subheading].contains(paragraph.block),
               NSMaxRange(selection) >= paragraph.range.location + paragraph.markerLength + paragraph.content.length {
                insertText(NSAttributedString(string: "\n", attributes: RichText.attributes(block: .body)), replacementRange: selection)
                typingAttributes = RichText.attributes(block: .body)
                return true
            }
            return false

        case #selector(insertTab(_:)):
            guard paragraph.list != nil else { return false }
            changeIndent(by: 1)
            return true

        case #selector(insertBacktab(_:)):
            guard paragraph.list != nil || paragraph.indent > 0 else { return false }
            changeIndent(by: -1)
            return true

        case #selector(deleteBackward(_:)):
            guard selection.length == 0, paragraph.markerLength > 0,
                  selection.location == paragraph.range.location + paragraph.markerLength
            else { return false }
            if paragraph.indent > 0 {
                changeIndent(by: -1)
            } else {
                rewrite(paragraph, block: .body, list: nil, indent: 0, number: 1, checked: false)
                setSelectedRange(NSRange(location: paragraph.range.location, length: 0))
            }
            return true

        default:
            return false
        }
    }

    /// Never let typed text pick up a marker, attachment or link from the
    /// character before the caret.
    func cleanTypingAttributes() {
        guard let storage = textStorage else { return }
        var typing = typingAttributes
        let had = typing[.museMarker] != nil || typing[.attachment] != nil || typing[.link] != nil
        typing[.museMarker] = nil
        typing[.museChecked] = nil
        typing[.attachment] = nil
        typing[.link] = nil
        if typing[.museBlock] == nil, storage.length > 0 {
            let paragraph = RichText.paragraph(in: storage, at: selectedRange().location)
            typing.merge(RichText.attributes(block: paragraph.block, list: paragraph.list, indent: paragraph.indent)) { old, _ in old }
        }
        if had || typing[.museBlock] != nil { typingAttributes = typing }
    }
}

// MARK: - SwiftUI wrapper

struct RichNoteEditor: NSViewRepresentable {
    var noteID: UUID
    var load: () -> NSAttributedString
    var controller: RichTextController
    var accent: NSColor
    var onChange: (UUID, NSAttributedString) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay

        // TextKit 1: precise control over attachments, markers and hit testing.
        let textView = MuseTextView(usingTextLayoutManager: false)
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainerInset = NSSize(width: 44, height: 18)
        textView.drawsBackground = false
        textView.isRichText = true
        textView.importsGraphics = true
        textView.allowsImageEditing = true
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.usesFontPanel = true
        textView.usesInspectorBar = false
        textView.isContinuousSpellCheckingEnabled = true
        textView.isAutomaticLinkDetectionEnabled = true
        textView.isAutomaticDataDetectionEnabled = false
        textView.isAutomaticQuoteSubstitutionEnabled = true
        textView.isAutomaticDashSubstitutionEnabled = true
        textView.isAutomaticTextReplacementEnabled = true
        textView.smartInsertDeleteEnabled = true
        textView.linkTextAttributes = [
            .foregroundColor: accent,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            .cursor: NSCursor.pointingHand
        ]
        textView.insertionPointColor = accent
        textView.delegate = context.coordinator
        textView.controller = controller

        scrollView.documentView = textView
        controller.textView = textView
        RichText.accent = accent
        context.coordinator.load(into: textView, noteID: noteID, text: load())
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? MuseTextView else { return }
        controller.textView = textView
        textView.controller = controller
        if RichText.accent != accent {
            RichText.accent = accent
            textView.insertionPointColor = accent
            textView.linkTextAttributes?[.foregroundColor] = accent
            textView.needsDisplay = true
        }
        if context.coordinator.noteID != noteID {
            context.coordinator.flush()
            context.coordinator.load(into: textView, noteID: noteID, text: load())
        }
    }

    static func dismantleNSView(_ scrollView: NSScrollView, coordinator: Coordinator) {
        coordinator.flush()
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: RichNoteEditor
        var noteID: UUID?
        private weak var textView: MuseTextView?
        private var saveTask: Task<Void, Never>?
        private var isDirty = false

        init(_ parent: RichNoteEditor) {
            self.parent = parent
        }

        func load(into textView: MuseTextView, noteID: UUID, text: NSAttributedString) {
            self.noteID = noteID
            self.textView = textView
            isDirty = false
            textView.textStorage?.setAttributedString(text)
            textView.undoManager?.removeAllActions()
            if text.length == 0 {
                textView.typingAttributes = RichText.newNoteTypingAttributes
            }
            textView.setSelectedRange(NSRange(location: text.length, length: 0))
            textView.scroll(.zero)
            parent.controller.refresh()
            if text.length == 0 {
                DispatchQueue.main.async { textView.window?.makeFirstResponder(textView) }
            }
        }

        /// Saves now if an edit is waiting (switching notes, closing).
        func flush() {
            saveTask?.cancel()
            guard isDirty, let noteID, let storage = textView?.textStorage else { return }
            isDirty = false
            parent.onChange(noteID, NSAttributedString(attributedString: storage))
        }

        func textDidChange(_ notification: Notification) {
            isDirty = true
            parent.controller.refresh()
            saveTask?.cancel()
            saveTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
                self?.flush()
            }
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            textView?.cleanTypingAttributes()
            parent.controller.refresh()
        }

        func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            (textView as? MuseTextView)?.handle(selector) ?? false
        }

        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            if let url = link as? URL ?? (link as? String).flatMap(URL.init(string:)) {
                NSWorkspace.shared.open(url)
                return true
            }
            return false
        }
    }
}
