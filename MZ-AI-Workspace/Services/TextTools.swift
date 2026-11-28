//
//  TextTools.swift
//  MZ-AI-Workspace
//
//  Small AppKit bridges: system dictation, Markdown formatting applied to the
//  focused text view, and PDF text extraction.
//

import AppKit
import PDFKit

// MARK: - Dictation

@MainActor
enum Dictation {
    /// Starts macOS dictation in whatever text view has focus — the same as
    /// Edit › Start Dictation. No microphone entitlement needed: the system
    /// handles capture and permission.
    @discardableResult
    static func start() -> Bool {
        NSApp.sendAction(Selector(("startDictation:")), to: nil, from: nil)
    }
}

// MARK: - Formatting

/// Applies Markdown to the selection of the focused multi-line text view
/// (a SwiftUI `TextEditor` is an `NSTextView` underneath). Going through
/// `insertText` keeps undo working and pushes the edit back into the binding.
@MainActor
enum TextFormatter {

    static var focusedEditor: NSTextView? {
        guard let view = NSApp.keyWindow?.firstResponder as? NSTextView, !view.isFieldEditor else { return nil }
        return view
    }

    /// `**bold**`, `_italic_`, `` `code` ``, `[text](url)`. Wraps the selection,
    /// or inserts a placeholder and selects it. Returns false if no editor has focus.
    @discardableResult
    static func wrap(prefix: String, suffix: String, placeholder: String) -> Bool {
        guard let view = focusedEditor else { return false }
        let text = view.string as NSString
        let range = view.selectedRange()
        let selected = range.length > 0 ? text.substring(with: range) : placeholder

        // Toggle off when the selection is already wrapped.
        if range.length > 0,
           range.location >= prefix.count,
           range.location + range.length + suffix.count <= text.length {
            let outer = NSRange(location: range.location - prefix.count, length: range.length + prefix.count + suffix.count)
            if text.substring(with: outer) == prefix + selected + suffix {
                view.insertText(selected, replacementRange: outer)
                view.setSelectedRange(NSRange(location: outer.location, length: (selected as NSString).length))
                return true
            }
        }

        view.insertText(prefix + selected + suffix, replacementRange: range)
        view.setSelectedRange(NSRange(location: range.location + (prefix as NSString).length, length: (selected as NSString).length))
        return true
    }

    /// Sets a line prefix ("# ", "- ", "> ") on every line the selection touches.
    /// Lines that already carry it lose it; other block prefixes are replaced.
    @discardableResult
    static func setLinePrefix(_ prefix: String) -> Bool {
        guard let view = focusedEditor else { return false }
        let text = view.string as NSString
        let lineRange = text.lineRange(for: view.selectedRange())
        let block = text.substring(with: lineRange)
        var lines = block.components(separatedBy: "\n")
        let trailingNewline = block.hasSuffix("\n")
        if trailingNewline { lines.removeLast() }

        let allHave = !prefix.isEmpty && lines.allSatisfy { $0.hasPrefix(prefix) }
        let rewritten = lines.map { line -> String in
            let bare = stripBlockPrefix(line)
            if prefix.isEmpty || allHave { return bare }
            return prefix + bare
        }
        let replacement = rewritten.joined(separator: "\n") + (trailingNewline ? "\n" : "")
        view.insertText(replacement, replacementRange: lineRange)
        return true
    }

    static func stripBlockPrefix(_ line: String) -> String {
        for prefix in ["### ", "## ", "# ", "- [ ] ", "- [x] ", "- ", "* ", "> "] where line.hasPrefix(prefix) {
            return String(line.dropFirst(prefix.count))
        }
        return line
    }
}

// MARK: - PDF

enum PDFText {
    static func extract(from url: URL) -> String? {
        guard let document = PDFDocument(url: url) else { return nil }
        return document.string
    }
}
