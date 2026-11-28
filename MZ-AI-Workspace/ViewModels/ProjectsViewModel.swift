//
//  ProjectsViewModel.swift
//  MZ-AI-Workspace
//

import Foundation
import Observation

enum ProjectFilter: String, CaseIterable, Identifiable {
    case all, pinned, archived

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "All"
        case .pinned: "Pinned"
        case .archived: "Archived"
        }
    }
}

enum ProjectTab: String, CaseIterable, Identifiable {
    case all, chats, boards, notes, files

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "All"
        case .chats: "Chats"
        case .boards: "Boards"
        case .notes: "Notes"
        case .files: "Files"
        }
    }
}

/// What the New project dialog is editing.
struct ProjectDraft {
    var name: String = ""
    var blurb: String = ""
    var color: ProjectColor = .cyan
    var instructions: String = ""
    var access: ProjectAccess = .justMe

    var isValid: Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

@MainActor
@Observable
final class ProjectsViewModel {

    private let store: WorkspaceStore

    private(set) var selectedID: UUID?
    var filter: ProjectFilter = .all
    var tab: ProjectTab = .all
    var draft = ProjectDraft()
    /// Set while the dialog edits an existing project instead of creating one.
    private(set) var editingID: UUID?
    var composer: String = ""

    init(store: WorkspaceStore) {
        self.store = store
    }

    var selected: Project? { store.project(selectedID) }

    var pinned: Project? { store.pinnedProject }

    var projects: [Project] {
        store.projects
            .filter { project in
                switch filter {
                case .all: !project.isArchived
                case .pinned: project.isPinned
                case .archived: project.isArchived
                }
            }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    /// The grid under the pinned card.
    var grid: [Project] {
        projects.filter { $0.id != pinned?.id || filter != .all }
    }

    func select(_ id: UUID?) {
        selectedID = id
        tab = .all
    }

    func counts(for project: Project) -> (chats: Int, boards: Int, notes: Int) {
        (
            store.chats(in: project.id).count,
            store.boards(in: project.id).count,
            store.notes(in: project.id).count
        )
    }

    func chats(in project: Project) -> [Chat] { store.chats(in: project.id) }
    func boards(in project: Project) -> [Board] { store.boards(in: project.id) }
    func notes(in project: Project) -> [Note] { store.notes(in: project.id) }

    func togglePin(_ project: Project) {
        var updated = project
        updated.isPinned.toggle()
        if updated.isPinned {
            for other in store.projects where other.isPinned && other.id != project.id {
                var cleared = other
                cleared.isPinned = false
                store.update(cleared)
            }
        }
        store.update(updated)
    }

    func setInstructions(_ text: String, for project: Project) {
        var updated = project
        updated.instructions = text
        store.update(updated)
    }

    // MARK: - New project

    func beginDraft() {
        draft = ProjectDraft()
        editingID = nil
    }

    var isEditing: Bool { editingID != nil }
    var editing: Project? { store.project(editingID) }

    func beginEdit(_ project: Project) {
        editingID = project.id
        draft = ProjectDraft(
            name: project.name,
            blurb: project.blurb,
            color: project.color,
            instructions: project.instructions,
            access: project.access
        )
    }

    /// Writes the dialog back into the project being edited.
    @discardableResult
    func saveEdit() -> Project? {
        guard draft.isValid, var project = store.project(editingID) else { return nil }
        project.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        project.blurb = draft.blurb
        project.color = draft.color
        project.instructions = draft.instructions
        project.access = draft.access
        store.update(project)
        editingID = nil
        draft = ProjectDraft()
        return project
    }

    func endEdit() {
        editingID = nil
        draft = ProjectDraft()
    }

    @discardableResult
    func createFromDraft() -> Project? {
        guard draft.isValid else { return nil }
        let project = Project(
            name: draft.name.trimmingCharacters(in: .whitespacesAndNewlines),
            blurb: draft.blurb,
            color: draft.color,
            instructions: draft.instructions,
            access: draft.access,
            members: [Collaborator(name: "You", colorHex: "333B4D", role: .owner)]
        )
        let created = store.createProject(project)
        selectedID = created.id
        draft = ProjectDraft()
        return created
    }

    func delete(_ project: Project) {
        store.deleteProject(project.id)
        if selectedID == project.id { selectedID = nil }
    }
}
