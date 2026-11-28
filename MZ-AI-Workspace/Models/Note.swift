//
//  Note.swift
//  MZ-AI-Workspace
//

import SwiftUI

/// Where a note came from — notes are the written half of the app:
/// chats and boards both collapse into one.
enum NoteOrigin: String, Codable, CaseIterable, Identifiable {
    case board, chat, checklist, blank

    var id: String { rawValue }

    var title: String {
        switch self {
        case .board: "From a board"
        case .chat: "From a chat"
        case .checklist: "Checklist"
        case .blank: "Written here"
        }
    }

    var systemImage: String {
        switch self {
        case .board: Icon.board
        case .chat: Icon.chat
        case .checklist: Icon.checklist
        case .blank: Icon.notes
        }
    }

    var filter: NoteFilter? {
        switch self {
        case .board: .boards
        case .chat: .chats
        case .checklist: .tasks
        case .blank: nil
        }
    }
}

enum NoteFilter: String, CaseIterable, Identifiable {
    case all, boards, chats, tasks

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "All"
        case .boards: "Boards"
        case .chats: "Chats"
        case .tasks: "Tasks"
        }
    }
}

struct NoteTask: Identifiable, Hashable, Codable {
    var id: UUID = UUID()
    var text: String
    var isDone: Bool = false
    var owner: String?
    var due: String?
}

struct Note: Identifiable, Hashable, Codable {
    var id: UUID = UUID()
    var title: String
    var snippet: String = ""
    var body: String = ""
    /// Pulled-out decision, drawn as the accent callout in the editor.
    var decision: String?
    var tasks: [NoteTask] = []
    var tags: [String] = []
    var origin: NoteOrigin = .blank
    var sourceTitle: String?
    var colorHex: String = "9CC6FF"
    var projectID: UUID?
    var updatedAt: Date = .now
    /// The rich document (archived NSAttributedString). `title`, `body`
    /// (Markdown), `snippet` and `tasks` are kept in step with it for lists,
    /// search, export and Muse. nil for notes not yet opened in the editor.
    var richText: Data?

    var color: Color { Color(hex: colorHex) }

    var originLabel: String {
        if let sourceTitle { "From \(sourceTitle)" } else { origin.title }
    }
}
