//
//  HomeViewModel.swift
//  MZ-AI-Workspace
//

import Foundation
import Observation

@MainActor
@Observable
final class HomeViewModel {

    private let store: WorkspaceStore

    var composer: String = ""
    /// Files attached in the Home composer, sent with the first message.
    var attachments: [Attachment] = []
    var selectedChip: String?

    let chips: [String] = [
        "Summarise the Q4 board",
        "Turn this chat into a note",
        "Draft a retro board",
        "Find that note about pricing"
    ]

    init(store: WorkspaceStore) {
        self.store = store
    }

    /// "Good morning" / "Good afternoon" / "Good evening", from the clock.
    var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 0..<5: "Still up"
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        default: "Good evening"
        }
    }

    var subtitle: String { "Open a board, pick up a thread, or start something new." }

    var featuredBoard: Board? { store.recentBoards.first }
    var recentBoards: [Board] { Array(store.recentBoards.prefix(3)) }
    var recentNotes: [Note] { Array(store.recentNotes.prefix(3)) }

    func pick(chip: String) {
        if selectedChip == chip {
            selectedChip = nil
        } else {
            selectedChip = chip
            composer = chip
        }
    }

    var canSend: Bool {
        !composer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty
    }

    func removeAttachment(_ attachment: Attachment) {
        attachments.removeAll { $0.id == attachment.id }
    }
}
