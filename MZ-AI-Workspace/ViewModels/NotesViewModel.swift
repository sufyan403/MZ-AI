//
//  NotesViewModel.swift
//  MZ-AI-Workspace
//

import Foundation
import Observation

@MainActor
@Observable
final class NotesViewModel {

    private let store: WorkspaceStore

    private(set) var selectedID: UUID?
    var filter: NoteFilter = .all
    var search: String = ""
    /// Show only notes carrying this tag.
    var tagFilter: String?
    var askField: String = ""
    /// Shown as "Saved" in the editor header after an edit lands.
    private(set) var savedAt: Date?

    init(store: WorkspaceStore) {
        self.store = store
    }

    var notes: [Note] {
        store.recentNotes
            .filter { note in
                switch filter {
                case .all: true
                default: note.origin.filter == filter
                }
            }
            .filter { note in
                guard let tagFilter else { return true }
                return note.tags.contains(tagFilter)
            }
            .filter { note in
                var term = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard !term.isEmpty else { return true }
                // "#billing" searches tags only.
                if term.hasPrefix("#") {
                    term.removeFirst()
                    return note.tags.contains { $0.lowercased().hasPrefix(term) }
                }
                return note.title.lowercased().contains(term)
                    || note.tags.contains { $0.lowercased().contains(term) }
                    || note.body.lowercased().contains(term)
                    || note.snippet.lowercased().contains(term)
            }
    }

    /// Every tag in use, most used first.
    var allTags: [String] {
        var counts: [String: Int] = [:]
        for note in store.notes { for tag in note.tags { counts[tag, default: 0] += 1 } }
        return counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.map(\.key)
    }

    func toggleTagFilter(_ tag: String) {
        tagFilter = tagFilter == tag ? nil : tag
    }

    var selected: Note? {
        store.note(selectedID) ?? notes.first
    }

    func select(_ id: UUID?) {
        selectedID = id
    }

    func update(_ note: Note) {
        store.update(note)
        savedAt = .now
    }

    func setTitle(_ title: String) {
        guard var note = selected else { return }
        note.title = title
        update(note)
    }

    func setBody(_ body: String) {
        guard var note = selected else { return }
        note.body = body
        note.snippet = String(body.replacingOccurrences(of: "\n", with: " ").prefix(120))
        update(note)
    }

    func toggle(_ task: NoteTask) {
        guard var note = selected,
              let index = note.tasks.firstIndex(where: { $0.id == task.id })
        else { return }
        note.tasks[index].isDone.toggle()
        update(note)
    }

    func addTask(_ text: String) {
        guard var note = selected, !text.isEmpty else { return }
        note.tasks.append(NoteTask(text: text))
        update(note)
    }

    /// Saves the editor's document and refreshes the plain fields from it.
    func saveRichText(_ text: NSAttributedString, for id: UUID) {
        guard var note = store.note(id) else { return }
        let summary = RichText.summary(of: text)
        note.richText = RichText.archive(text)
        note.title = summary.title
        note.body = summary.bodyMarkdown
        note.snippet = summary.snippet
        note.tasks = summary.tasks
        // The decision now lives in the document as a block quote.
        note.decision = nil
        update(note)
    }

    func deleteTask(_ task: NoteTask) {
        guard var note = selected else { return }
        note.tasks.removeAll { $0.id == task.id }
        update(note)
    }

    func editTask(_ task: NoteTask, text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var note = selected, !clean.isEmpty,
              let index = note.tasks.firstIndex(where: { $0.id == task.id })
        else { return }
        note.tasks[index].text = clean
        update(note)
    }

    func removeTag(_ tag: String) {
        guard let note = selected else { return }
        removeTag(tag, from: note.id)
    }

    func removeTag(_ tag: String, from id: UUID) {
        guard var note = store.note(id) else { return }
        note.tags.removeAll { $0 == tag }
        update(note)
        // Clear the filter once nothing carries the tag any more.
        if tagFilter == tag, !store.notes.contains(where: { $0.tags.contains(tag) }) { tagFilter = nil }
    }

    func clearDecision() {
        guard var note = selected else { return }
        note.decision = nil
        update(note)
    }

    func delete(_ note: Note) {
        store.deleteNote(note.id)
        if selectedID == note.id || selectedID == nil { selectedID = notes.first?.id }
    }

    var savedLabel: String {
        guard let savedAt else { return "Saved" }
        return savedAt.timeIntervalSinceNow > -3 ? "Saved just now" : "Saved"
    }
}
