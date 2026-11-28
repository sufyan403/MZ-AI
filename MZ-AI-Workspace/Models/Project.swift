//
//  Project.swift
//  MZ-AI-Workspace
//

import SwiftUI

/// The five project colours offered by the New project dialog.
enum ProjectColor: String, Codable, CaseIterable, Identifiable {
    case blue, cyan, mint, sand, pink

    var id: String { rawValue }

    var title: String {
        switch self {
        case .blue: "Blue"
        case .cyan: "Cyan"
        case .mint: "Mint"
        case .sand: "Sand"
        case .pink: "Pink"
        }
    }

    var hex: String {
        switch self {
        case .blue: "9CC6FF"
        case .cyan: "5CC8F2"
        case .mint: "A9E5C8"
        case .sand: "F2D98D"
        case .pink: "F3A7C8"
        }
    }

    var color: Color { Color(hex: hex) }
}

enum ProjectAccess: String, Codable, CaseIterable, Identifiable {
    case justMe, team

    var id: String { rawValue }

    var title: String {
        switch self {
        case .justMe: "Just me"
        case .team: "Shared with team"
        }
    }

    var blurb: String {
        switch self {
        case .justMe: "Private until you invite someone."
        case .team: "Anyone on the team can open and edit."
        }
    }
}

struct Project: Identifiable, Hashable, Codable {
    var id: UUID = UUID()
    var name: String
    var blurb: String = ""
    var color: ProjectColor = .blue
    /// What Muse should follow in every chat inside this project.
    var instructions: String = ""
    var access: ProjectAccess = .justMe
    var isPinned: Bool = false
    var isArchived: Bool = false
    var members: [Collaborator] = []
    var knowledgeFiles: [String] = []
    var updatedAt: Date = .now

    var isShared: Bool { access == .team }
}
