//
//  Chat.swift
//  MZ-AI-Workspace
//

import Foundation

enum MessageRole: String, Codable {
    case user, assistant
}

/// The collapsed tool strip above a reply ("Read 3 files from Drive · 2.4s").
struct ToolRun: Hashable, Codable {
    var summary: String
    var detail: String = ""
    var duration: Double = 0
    var systemImage: String = "doc"
}

/// A cited source attached to a reply.
struct SourceRef: Identifiable, Hashable, Codable {
    var id: UUID = UUID()
    var title: String
    var detail: String
}

struct Message: Identifiable, Hashable, Codable {
    var id: UUID = UUID()
    var role: MessageRole
    var text: String
    var toolRun: ToolRun?
    var sources: [SourceRef] = []
    var createdAt: Date = .now
    /// True while the reply is still arriving.
    var isStreaming: Bool = false
    /// Set when sending failed (offline, cancelled) so the row can offer a retry.
    var failureReason: String?
    /// Files sent with a user message. Optional so older workspaces still decode.
    var attachments: [Attachment]?
    /// Thumbs up / down the user gave a reply.
    var feedback: MessageFeedback?
}

/// Something a chat produced — shown in the right rail.
struct ChatArtifact: Identifiable, Hashable, Codable {
    enum Kind: String, Codable {
        case note, board, file
    }

    var id: UUID = UUID()
    var kind: Kind
    var title: String
    var detail: String
}

struct Chat: Identifiable, Hashable, Codable {
    var id: UUID = UUID()
    var title: String
    var projectID: UUID?
    var messages: [Message] = []
    var artifacts: [ChatArtifact] = []
    var isPinned: Bool = false
    var createdAt: Date = .now
    var updatedAt: Date = .now

    var preview: String {
        messages.last?.text.replacingOccurrences(of: "\n", with: " ") ?? "No messages yet"
    }
}
