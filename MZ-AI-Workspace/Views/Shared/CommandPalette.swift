//
//  CommandPalette.swift
//  MZ-AI-Workspace
//
//  ⌘K — search everything, or jump straight to an action.
//

import SwiftUI

struct CommandPalette: View {
    @Environment(AppModel.self) private var app
    var theme: MuseTheme
    var onClose: () -> Void

    @State private var term = ""
    @State private var highlighted = 0
    @FocusState private var focused: Bool

    private var hits: [WorkspaceStore.SearchHit] { app.store.search(term) }

    private struct PaletteAction: Identifiable {
        var id: String { title }
        var title: String
        var systemImage: String
        var shortcut: String?
        var perform: () -> Void
    }

    private var actions: [PaletteAction] {
        [
            PaletteAction(title: "New chat", systemImage: Icon.chat, shortcut: "⌘N") { app.newChat() },
            PaletteAction(title: "New board", systemImage: Icon.board, shortcut: "⇧⌘B") { app.newBoard() },
            PaletteAction(title: "New note", systemImage: Icon.notes, shortcut: "⇧⌘N") { app.newNote() },
            PaletteAction(title: "New project…", systemImage: Icon.projects, shortcut: "⇧⌘P") { app.presentNewProject() },
            PaletteAction(title: "Summarise a document…", systemImage: Icon.summarise, shortcut: nil) { app.summariseDocument() },
            PaletteAction(title: "Open Projects", systemImage: Icon.projects, shortcut: "⌘4") { app.openProjects() },
            PaletteAction(title: "Settings…", systemImage: Icon.settings, shortcut: "⌘,") { app.openSettings() },
            PaletteAction(title: "Plans", systemImage: Icon.brand, shortcut: nil) { app.presentUpgrade() }
        ]
    }

    /// Rows the arrow keys move through: actions when empty, hits otherwise.
    private var rowCount: Int { term.count < 2 ? actions.count : hits.count }

    private func activate(_ index: Int) {
        if term.count < 2 {
            guard actions.indices.contains(index) else { return }
            onClose()
            actions[index].perform()
        } else if hits.indices.contains(index) {
            app.open(hits[index])
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            searchRow
            Rectangle().fill(theme.hairline).frame(height: 1)
            results
        }
        .frame(width: 620)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous).fill(theme.popoverFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(theme.cardStroke.opacity(1.4), lineWidth: 1)
        )
        .shadow(color: theme.shadow.opacity(0.6), radius: 40, y: 22)
        .onAppear { focused = true }
        .onExitCommand(perform: onClose)
    }

    private var searchRow: some View {
        HStack(spacing: 10) {
            Image(systemName: Icon.search)
                .font(.muse(14, weight: .medium))
                .foregroundStyle(theme.textMuted)
            TextField("Search chats, boards, notes and projects", text: $term)
                .textFieldStyle(.plain)
                .font(.muse(15))
                .foregroundStyle(theme.textPrimary)
                .focused($focused)
                .onSubmit { activate(highlighted) }
                .onChange(of: term) { _, _ in highlighted = 0 }
                .onKeyPress(.downArrow) {
                    guard rowCount > 0 else { return .handled }
                    highlighted = min(highlighted + 1, rowCount - 1)
                    return .handled
                }
                .onKeyPress(.upArrow) {
                    highlighted = max(highlighted - 1, 0)
                    return .handled
                }
            Text("esc")
                .font(.muse(11, weight: .medium))
                .foregroundStyle(theme.textMuted)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(theme.cardFillHover))
        }
        .padding(.horizontal, 18)
        .frame(height: 54)
    }

    private var results: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 4) {
                if term.count < 2 {
                    SectionLabel(text: "Actions", theme: theme).padding(.horizontal, 12).padding(.top, 8)
                    ForEach(Array(actions.enumerated()), id: \.element.id) { index, item in
                        action(item.title, item.systemImage, item.shortcut, isHighlighted: index == highlighted) {
                            activate(index)
                        }
                    }
                } else if hits.isEmpty {
                    Text("Nothing matches “\(term)”.")
                        .font(.muse(13))
                        .foregroundStyle(theme.textTertiary)
                        .padding(20)
                } else {
                    ForEach(Array(hits.enumerated()), id: \.element.id) { index, hit in
                        HoverCardRow(theme: theme, isSelected: index == highlighted, radius: Metric.smallRadius, padding: EdgeInsets(top: 9, leading: 12, bottom: 9, trailing: 12)) {
                            HStack(spacing: 10) {
                                Image(systemName: icon(for: hit.kind))
                                    .font(.muse(12, weight: .medium))
                                    .foregroundStyle(theme.accent)
                                    .frame(width: 16)
                                Text(hit.title)
                                    .font(.muse(13.5, weight: .medium))
                                    .foregroundStyle(theme.textPrimary)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                                Text(hit.detail)
                                    .font(.muse(11.5))
                                    .foregroundStyle(theme.textMuted)
                            }
                        } action: {
                            app.open(hit)
                        }
                    }
                }
            }
            .padding(8)
        }
        .scrollIndicators(.never)
        .frame(maxHeight: 340)
    }

    private func action(_ title: String, _ systemImage: String, _ shortcut: String?, isHighlighted: Bool, perform: @escaping () -> Void) -> some View {
        HoverCardRow(theme: theme, isSelected: isHighlighted, radius: Metric.smallRadius, padding: EdgeInsets(top: 9, leading: 12, bottom: 9, trailing: 12)) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.muse(12, weight: .medium))
                    .foregroundStyle(theme.accent)
                    .frame(width: 16)
                Text(title)
                    .font(.muse(13.5, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                Spacer(minLength: 0)
                if let shortcut {
                    Text(shortcut)
                        .font(.muse(11.5))
                        .foregroundStyle(theme.textMuted)
                }
            }
        } action: {
            perform()
        }
    }

    private func icon(for kind: WorkspaceStore.SearchHit.Kind) -> String {
        switch kind {
        case .chat: Icon.chat
        case .board: Icon.board
        case .note: Icon.notes
        case .project: Icon.projects
        }
    }
}
