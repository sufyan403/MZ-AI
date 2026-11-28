//
//  MarkdownExport.swift
//  MZ-AI-Workspace
//
//  Plain-Markdown renderings of a chat, a note and a board — used by Copy,
//  Export… and the system share sheet.
//

import Foundation

enum MarkdownExport {

    static func chat(_ chat: Chat) -> String {
        var lines = ["# \(chat.title)", ""]
        for message in chat.messages where !message.text.isEmpty {
            lines.append(message.role == .user ? "**You**" : "**Muse**")
            lines.append("")
            lines.append(message.text)
            for attachment in message.attachments ?? [] {
                lines.append("")
                lines.append("📎 \(attachment.name)")
            }
            for source in message.sources {
                lines.append("")
                lines.append("> Source: \(source.title) — \(source.detail)")
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    static func note(_ note: Note) -> String {
        if note.richText != nil {
            var text = RichText.markdown(of: RichText.document(for: note))
            if !note.tags.isEmpty {
                text += "\n\n" + note.tags.map { "#\($0)" }.joined(separator: " ")
            }
            return text + "\n"
        }
        var lines = ["# \(note.title)", ""]
        if !note.tags.isEmpty {
            lines.append(note.tags.map { "#\($0)" }.joined(separator: " "))
            lines.append("")
        }
        if !note.body.isEmpty {
            lines.append(note.body)
            lines.append("")
        }
        if let decision = note.decision {
            lines.append("> **Decision:** \(decision)")
            lines.append("")
        }
        if !note.tasks.isEmpty {
            lines.append("## Next steps")
            lines.append("")
            for task in note.tasks {
                var line = "- [\(task.isDone ? "x" : " ")] \(task.text)"
                if let owner = task.owner { line += " — \(owner)" }
                if let due = task.due { line += ", \(due)" }
                lines.append(line)
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    static func board(_ board: Board) -> String {
        var lines = ["# \(board.title)", ""]
        if let summary = board.summary {
            lines.append(summary.headline)
            lines.append("")
        }

        let stickies = board.items.filter { $0.kind == .sticky && !$0.text.isEmpty }
        let grouped = Dictionary(grouping: stickies) { $0.cluster ?? "Ungrouped" }
        let order = (board.summary?.themes ?? []) + ["Ungrouped"]
        for theme in order {
            guard let items = grouped[theme], !items.isEmpty else { continue }
            lines.append("## \(theme)")
            lines.append("")
            lines.append(contentsOf: items.map { "- \($0.text.replacingOccurrences(of: "\n", with: " "))" })
            lines.append("")
        }
        for (theme, items) in grouped where !order.contains(theme) {
            lines.append("## \(theme)")
            lines.append("")
            lines.append(contentsOf: items.map { "- \($0.text.replacingOccurrences(of: "\n", with: " "))" })
            lines.append("")
        }

        let decisions = board.items.filter { $0.kind == .decision && !$0.text.isEmpty }
        if !decisions.isEmpty {
            lines.append("## Decisions")
            lines.append("")
            lines.append(contentsOf: decisions.map { "- \($0.text)" })
            lines.append("")
        }
        let texts = board.items.filter { $0.kind == .text && !$0.text.isEmpty }
        if !texts.isEmpty {
            lines.append("## Notes on the board")
            lines.append("")
            lines.append(contentsOf: texts.map { "- \($0.text)" })
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }
}
