//
//  Collaborator.swift
//  MZ-AI-Workspace
//

import SwiftUI

enum MemberRole: String, Codable, CaseIterable, Identifiable {
    case owner, editor, viewer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .owner: "Owner"
        case .editor: "Editor"
        case .viewer: "Viewer"
        }
    }
}

struct Collaborator: Identifiable, Hashable, Codable {
    var id: UUID = UUID()
    var name: String
    var colorHex: String
    var role: MemberRole = .editor
    /// Set when the person is live on a board.
    var cursor: CGPoint?
    /// Invited but not joined yet.
    var email: String?
    var isPending: Bool?

    var initials: String {
        let parts = name
            .split(separator: " ")
            .compactMap { $0.first }
            .prefix(2)
            .map(String.init)
        return parts.joined().uppercased()
    }

    var color: Color { Color(hex: colorHex) }
}
