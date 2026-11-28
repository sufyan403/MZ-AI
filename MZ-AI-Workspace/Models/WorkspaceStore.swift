//
//  WorkspaceStore.swift
//  MZ-AI-Workspace
//
//  The model layer: one observable owner of chats, boards, notes and projects.
//  View models read and mutate it; it tells the app when something changed so
//  the snapshot can be written to disk.
//

import Foundation
import Observation

@MainActor
@Observable
final class WorkspaceStore {

    var projects: [Project]
    var chats: [Chat]
    var notes: [Note]
    var boards: [Board]

    /// Called after every mutation — the app uses it to debounce a save.
    @ObservationIgnored var didChange: (() -> Void)?

    init(snapshot: WorkspaceSnapshot = WorkspaceSnapshot()) {
        projects = snapshot.projects
        chats = snapshot.chats
        notes = snapshot.notes
        boards = snapshot.boards
    }

    var snapshot: WorkspaceSnapshot {
        WorkspaceSnapshot(projects: projects, chats: chats, notes: notes, boards: boards)
    }

    private func changed() { didChange?() }

    // MARK: - Lookups

    func chat(_ id: UUID?) -> Chat? {
        guard let id else { return nil }
        return chats.first { $0.id == id }
    }

    func board(_ id: UUID?) -> Board? {
        guard let id else { return nil }
        return boards.first { $0.id == id }
    }

    func note(_ id: UUID?) -> Note? {
        guard let id else { return nil }
        return notes.first { $0.id == id }
    }

    func project(_ id: UUID?) -> Project? {
        guard let id else { return nil }
        return projects.first { $0.id == id }
    }

    // MARK: - Ordered views

    var pinnedChats: [Chat] {
        chats.filter(\.isPinned).sorted { $0.updatedAt > $1.updatedAt }
    }

    var todayChats: [Chat] {
        chats
            .filter { !$0.isPinned && Calendar.current.isDateInToday($0.updatedAt) }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    var earlierChats: [Chat] {
        chats
            .filter { !$0.isPinned && !Calendar.current.isDateInToday($0.updatedAt) }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    func chats(in projectID: UUID) -> [Chat] {
        chats.filter { $0.projectID == projectID }.sorted { $0.updatedAt > $1.updatedAt }
    }

    func notes(in projectID: UUID) -> [Note] {
        notes.filter { $0.projectID == projectID }.sorted { $0.updatedAt > $1.updatedAt }
    }

    func boards(in projectID: UUID) -> [Board] {
        boards.filter { $0.projectID == projectID }.sorted { $0.updatedAt > $1.updatedAt }
    }

    var recentBoards: [Board] {
        boards.sorted { $0.updatedAt > $1.updatedAt }
    }

    var recentNotes: [Note] {
        notes.sorted { $0.updatedAt > $1.updatedAt }
    }

    var pinnedProject: Project? {
        projects.first(where: \.isPinned)
    }

    // MARK: - Chats

    @discardableResult
    func createChat(title: String = "New chat", projectID: UUID? = nil) -> Chat {
        let chat = Chat(title: title, projectID: projectID)
        chats.insert(chat, at: 0)
        changed()
        return chat
    }

    func update(_ chat: Chat) {
        guard let index = chats.firstIndex(where: { $0.id == chat.id }) else { return }
        var updated = chat
        updated.updatedAt = .now
        chats[index] = updated
        changed()
    }

    func deleteChat(_ id: UUID) {
        chats.removeAll { $0.id == id }
        changed()
    }

    func togglePin(chat id: UUID) {
        guard let index = chats.firstIndex(where: { $0.id == id }) else { return }
        chats[index].isPinned.toggle()
        changed()
    }

    // MARK: - Notes

    @discardableResult
    func createNote(
        title: String = "New Note",
        origin: NoteOrigin = .blank,
        projectID: UUID? = nil
    ) -> Note {
        let note = Note(title: title, origin: origin, projectID: projectID)
        notes.insert(note, at: 0)
        changed()
        return note
    }

    func update(_ note: Note) {
        guard let index = notes.firstIndex(where: { $0.id == note.id }) else { return }
        var updated = note
        updated.updatedAt = .now
        notes[index] = updated
        changed()
    }

    func deleteNote(_ id: UUID) {
        notes.removeAll { $0.id == id }
        changed()
    }

    /// "Save to note" on a reply, and "Write it to a note" on a board.
    @discardableResult
    func makeNote(from message: Message, in chat: Chat) -> Note {
        let firstLine = message.text
            .split(separator: "\n")
            .first
            .map(String.init) ?? chat.title

        var note = Note(
            title: chat.title,
            snippet: String(firstLine.prefix(120)),
            body: message.text,
            origin: .chat,
            sourceTitle: "this chat",
            colorHex: "A99BF5",
            projectID: chat.projectID
        )
        note.tags = ["saved"]
        notes.insert(note, at: 0)
        changed()
        return note
    }

    @discardableResult
    func makeNote(from board: Board) -> Note {
        let summary = board.summary
        var note = Note(
            title: "\(board.title), written up",
            snippet: summary?.headline ?? "Written from the board.",
            body: (summary?.themes ?? []).enumerated()
                .map { "\($0.offset + 1). \($0.element)" }
                .joined(separator: "\n"),
            origin: .board,
            sourceTitle: "\(board.title) board",
            colorHex: board.accentHex,
            projectID: board.projectID
        )
        note.tags = ["board"]
        notes.insert(note, at: 0)
        changed()
        return note
    }

    // MARK: - Boards

    @discardableResult
    func createBoard(title: String = "Untitled board", projectID: UUID? = nil) -> Board {
        let board = Board(title: title, projectID: projectID)
        boards.insert(board, at: 0)
        changed()
        return board
    }

    func update(_ board: Board) {
        guard let index = boards.firstIndex(where: { $0.id == board.id }) else { return }
        var updated = board
        updated.updatedAt = .now
        boards[index] = updated
        changed()
    }

    func deleteBoard(_ id: UUID) {
        boards.removeAll { $0.id == id }
        changed()
    }

    // MARK: - Projects

    @discardableResult
    func createProject(_ project: Project) -> Project {
        projects.insert(project, at: 0)
        changed()
        return project
    }

    func update(_ project: Project) {
        guard let index = projects.firstIndex(where: { $0.id == project.id }) else { return }
        var updated = project
        updated.updatedAt = .now
        projects[index] = updated
        changed()
    }

    func deleteProject(_ id: UUID) {
        projects.removeAll { $0.id == id }
        chats.indices.forEach { if chats[$0].projectID == id { chats[$0].projectID = nil } }
        notes.indices.forEach { if notes[$0].projectID == id { notes[$0].projectID = nil } }
        boards.indices.forEach { if boards[$0].projectID == id { boards[$0].projectID = nil } }
        changed()
    }

    // MARK: - Moving between projects

    func move(chat id: UUID, to projectID: UUID?) {
        guard var chat = self.chat(id) else { return }
        chat.projectID = projectID
        update(chat)
    }

    func move(note id: UUID, to projectID: UUID?) {
        guard var note = self.note(id) else { return }
        note.projectID = projectID
        update(note)
    }

    func move(board id: UUID, to projectID: UUID?) {
        guard var board = self.board(id) else { return }
        board.projectID = projectID
        update(board)
    }

    // MARK: - Duplicating

    @discardableResult
    func duplicate(note id: UUID) -> Note? {
        guard var copy = note(id) else { return nil }
        copy.id = UUID()
        copy.title += " copy"
        copy.tasks = copy.tasks.map { var task = $0; task.id = UUID(); return task }
        copy.updatedAt = .now
        notes.insert(copy, at: 0)
        changed()
        return copy
    }

    @discardableResult
    func duplicate(board id: UUID) -> Board? {
        guard var copy = board(id) else { return nil }
        copy.id = UUID()
        copy.title += " copy"
        copy.collaborators = []
        copy.isStarred = false
        // Fresh ids, with connectors re-pointed at the copied items.
        var mapping: [UUID: UUID] = [:]
        copy.items = copy.items.map { item in
            var fresh = item
            fresh.id = UUID()
            mapping[item.id] = fresh.id
            return fresh
        }
        copy.connectors = copy.connectors.map { connector in
            var fresh = connector
            fresh.id = UUID()
            fresh.fromItemID = connector.fromItemID.flatMap { mapping[$0] }
            fresh.toItemID = connector.toItemID.flatMap { mapping[$0] }
            return fresh
        }
        copy.updatedAt = .now
        boards.insert(copy, at: 0)
        changed()
        return copy
    }

    // MARK: - Project state

    func setArchived(_ archived: Bool, project id: UUID) {
        guard var project = project(id) else { return }
        project.isArchived = archived
        if archived { project.isPinned = false }
        update(project)
    }

    // MARK: - Search

    struct SearchHit: Identifiable, Hashable {
        enum Kind: String {
            case chat, board, note, project
        }

        var id: UUID
        var kind: Kind
        var title: String
        var detail: String
    }

    func search(_ term: String, limit: Int = 12) -> [SearchHit] {
        let needle = term.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard needle.count > 1 else { return [] }

        var hits: [SearchHit] = []

        for chat in chats where chat.title.lowercased().contains(needle)
            || chat.messages.contains(where: { $0.text.lowercased().contains(needle) }) {
            hits.append(SearchHit(id: chat.id, kind: .chat, title: chat.title, detail: "Chat"))
        }
        for board in boards where board.title.lowercased().contains(needle)
            || board.items.contains(where: { $0.text.lowercased().contains(needle) }) {
            hits.append(SearchHit(id: board.id, kind: .board, title: board.title, detail: "Board"))
        }
        for note in notes where note.title.lowercased().contains(needle)
            || note.body.lowercased().contains(needle) {
            hits.append(SearchHit(id: note.id, kind: .note, title: note.title, detail: "Note"))
        }
        for project in projects where project.name.lowercased().contains(needle) {
            hits.append(SearchHit(id: project.id, kind: .project, title: project.name, detail: "Project"))
        }

        return Array(hits.prefix(limit))
    }
}
