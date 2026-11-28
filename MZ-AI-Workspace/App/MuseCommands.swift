//
//  MuseCommands.swift
//  MZ-AI-Workspace
//
//  Menu bar and keyboard shortcuts — the part that makes it feel like a
//  Mac app rather than a window with buttons in it.
//

import SwiftUI

struct MuseCommands: Commands {
    var model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") { model.openSettings() }
                .keyboardShortcut(",", modifiers: .command)
        }

        CommandGroup(replacing: .newItem) {
            Button("New Chat") { model.newChat() }
                .keyboardShortcut("n", modifiers: .command)
            Button("New Board") { model.newBoard() }
                .keyboardShortcut("b", modifiers: [.command, .shift])
            Button("New Note") { model.newNote() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Divider()
            Button("New Project…") { model.presentNewProject() }
            .keyboardShortcut("p", modifiers: [.command, .shift])
        }

        CommandGroup(after: .saveItem) {
            Button("Save Workspace Now") { model.saveNow() }
                .keyboardShortcut("s", modifiers: .command)
        }

        CommandMenu("Go") {
            Button("Search Everything…") { model.isSearchPresented = true }
                .keyboardShortcut("k", modifiers: .command)
            Divider()
            Button("Home") { model.openHome() }
                .keyboardShortcut("1", modifiers: .command)
            Button("Workspace") {
                model.openWorkspace()
            }
            .keyboardShortcut("2", modifiers: .command)
            Button("Notes") { model.openNotes() }
                .keyboardShortcut("3", modifiers: .command)
            Button("Projects") { model.openProjects() }
                .keyboardShortcut("4", modifiers: .command)
            Divider()
            Button("Back") { model.goBack() }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(!model.canGoBack)
        }

        CommandGroup(after: .sidebar) {
            Button(model.isSidebarCollapsed ? "Expand Sidebar" : "Collapse Sidebar") {
                model.toggleSidebar()
            }
            .keyboardShortcut("s", modifiers: [.command, .control])
        }
    }
}
