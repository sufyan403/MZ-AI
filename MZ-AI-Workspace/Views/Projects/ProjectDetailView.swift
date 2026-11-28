//
//  ProjectDetailView.swift
//  MZ-AI-Workspace
//
//  Inside a project: tabs filter its chats, boards, notes and files; the
//  right panel holds the instructions Muse follows and the project knowledge;
//  the composer starts a new chat already in it.
//

import SwiftUI

struct ProjectDetailView: View {
    @Environment(AppModel.self) private var app
    var project: Project
    var theme: MuseTheme

    @State private var isEditingInstructions = false
    @State private var instructionsDraft = ""

    private var vm: ProjectsViewModel { app.projects }

    var body: some View {
        VStack(spacing: 0) {
            header
            HStack(spacing: 0) {
                main
                sidePanel
            }
        }
        .onAppear { instructionsDraft = project.instructions }
        .onChange(of: project.id) { _, _ in
            instructionsDraft = project.instructions
            isEditingInstructions = false
        }
    }

    // MARK: Header

    private var header: some View {
        ScreenHeader(theme: theme) {
            HStack(spacing: 10) {
                IconButton(systemImage: Icon.chevronLeft, label: "Back to projects", theme: theme, size: 28) {
                    app.openProjects()
                }
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(project.color.color)
                    .frame(width: 10, height: 10)
                Text(project.name)
                    .font(.muse(13.5, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
            }
        } trailing: {
            HStack(spacing: 10) {
                MoreMenu(theme: theme) {
                    Button("Project Settings…") { app.editProject(project.id) }
                    Button(project.isPinned ? "Unpin" : "Pin to Top") { vm.togglePin(project) }
                    Divider()
                    Button("New Chat Here") { app.newChat(in: project.id) }
                    Button("New Board Here") { app.newBoard(in: project.id) }
                    Button("New Note Here") { app.newNote(in: project.id) }
                    Button("Add Files…") { app.addKnowledge(to: project.id) }
                    Divider()
                    Button(project.isArchived ? "Restore from Archive" : "Archive") { app.toggleArchive(project.id) }
                    Button("Delete Project", role: .destructive) { app.deleteProject(project.id) }
                }
            }
        }
    }

    // MARK: Main column

    private var main: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                Text(project.blurb)
                    .font(.muse(13.5))
                    .lineSpacing(2)
                    .foregroundStyle(theme.textSecondary)
                    .frame(maxWidth: 620, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    ForEach(ProjectTab.allCases) { tab in
                        TabButton(title: label(for: tab), isSelected: vm.tab == tab, theme: theme) {
                            withAnimation(Motion.select) { vm.tab = tab }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .hairline(theme, edge: .bottom)
            }
            .padding(.horizontal, 26)
            .padding(.top, 22)

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 8) {
                    content
                }
                .padding(.horizontal, 26)
                .padding(.top, 16)
                .padding(.bottom, 8)
            }
            .scrollIndicators(.never)

            composer
        }
        .frame(maxWidth: .infinity)
    }

    private func label(for tab: ProjectTab) -> String {
        let counts = vm.counts(for: project)
        switch tab {
        case .all: return tab.title
        case .chats: return "\(tab.title) \(counts.chats)"
        case .boards: return "\(tab.title) \(counts.boards)"
        case .notes: return "\(tab.title) \(counts.notes)"
        case .files: return "\(tab.title) \(project.knowledgeFiles.count)"
        }
    }

    @ViewBuilder
    private var content: some View {
        switch vm.tab {
        case .all:
            pinnedSection
            SectionLabel(text: "Recent", theme: theme)
                .padding(.top, 10)
                .padding(.leading, 2)
            ForEach(vm.chats(in: project)) { chat in
                chatRow(chat)
            }
            ForEach(vm.notes(in: project).dropFirst()) { note in
                noteRow(note)
            }
            ForEach(vm.boards(in: project).dropFirst()) { board in
                boardRow(board)
            }
            if vm.chats(in: project).isEmpty && vm.notes(in: project).isEmpty && vm.boards(in: project).isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    emptyTab("Nothing in this project yet. Start a chat below, or add one of these:")
                    HStack(spacing: 8) {
                        SoftButton(title: "New board", systemImage: Icon.board, theme: theme) { app.newBoard(in: project.id) }
                        SoftButton(title: "New note", systemImage: Icon.notes, theme: theme) { app.newNote(in: project.id) }
                        SoftButton(title: "Add files", systemImage: Icon.file, theme: theme) { app.addKnowledge(to: project.id) }
                    }
                }
            }
        case .chats:
            tabAction("New chat in \(project.name)", Icon.chat) { app.newChat(in: project.id) }
            ForEach(vm.chats(in: project)) { chat in chatRow(chat) }
            if vm.chats(in: project).isEmpty { emptyTab("No chats in this project yet.") }
        case .boards:
            tabAction("New board in \(project.name)", Icon.board) { app.newBoard(in: project.id) }
            ForEach(vm.boards(in: project)) { board in boardRow(board) }
            if vm.boards(in: project).isEmpty { emptyTab("No boards in this project yet.") }
        case .notes:
            tabAction("New note in \(project.name)", Icon.notes) { app.newNote(in: project.id) }
            ForEach(vm.notes(in: project)) { note in noteRow(note) }
            if vm.notes(in: project).isEmpty { emptyTab("No notes in this project yet.") }
        case .files:
            tabAction("Add files…", Icon.file) { app.addKnowledge(to: project.id) }
            ForEach(project.knowledgeFiles, id: \.self) { file in fileRow(file) }
            if project.knowledgeFiles.isEmpty { emptyTab("No files added as project knowledge.") }
        }
    }

    @ViewBuilder
    private var pinnedSection: some View {
        if let board = vm.boards(in: project).first {
            SectionLabel(text: "Pinned in this project", theme: theme)
                .padding(.leading, 2)
            boardRow(board, isPinned: true)
        }
        if let note = vm.notes(in: project).first {
            noteRow(note, isPinned: true)
        }
    }

    private func tabAction(_ title: String, _ systemImage: String, action: @escaping () -> Void) -> some View {
        HoverCardRow(theme: theme, radius: 14, padding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14)) {
            HStack(spacing: 10) {
                Image(systemName: Icon.plus)
                    .font(.muse(11, weight: .bold))
                    .foregroundStyle(theme.accent)
                    .frame(width: 16)
                Image(systemName: systemImage)
                    .font(.muse(12, weight: .medium))
                    .foregroundStyle(theme.textMuted)
                Text(title)
                    .font(.muse(13, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                Spacer(minLength: 0)
            }
        } action: {
            action()
        }
    }

    private func emptyTab(_ message: String) -> some View {
        Text(message)
            .font(.muse(13))
            .foregroundStyle(theme.textTertiary)
            .padding(.top, 24)
    }

    private func boardRow(_ board: Board, isPinned: Bool = false) -> some View {
        HoverCardRow(theme: theme, isSelected: isPinned, radius: 14, padding: EdgeInsets(top: 13, leading: 14, bottom: 13, trailing: 14)) {
            HStack(spacing: 12) {
                tile(Icon.board, board.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(board.title)
                        .font(.muse(14, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                    Text("Board · \(board.stickyCount) stickies, \(board.summary?.themes.count ?? 0) themes")
                        .font(.muse(12))
                        .foregroundStyle(theme.textTertiary)
                }
                Spacer(minLength: 0)
            }
        } action: {
            app.open(board: board.id)
        }
        .contextMenu {
            Button("Open") { app.open(board: board.id) }
            Button("Rename…") { app.renameBoard(board.id) }
            Button("Duplicate") { app.duplicateBoard(board.id) }
            MoveToProjectMenu(currentProjectID: board.projectID) { app.moveBoard(board.id, to: $0) }
            Divider()
            Button("Delete", role: .destructive) { app.deleteBoard(board.id) }
        }
    }

    private func noteRow(_ note: Note, isPinned: Bool = false) -> some View {
        HoverCardRow(theme: theme, isSelected: false, radius: 14, padding: EdgeInsets(top: 13, leading: 14, bottom: 13, trailing: 14)) {
            HStack(spacing: 12) {
                if isPinned {
                    tile(Icon.notes, theme.violet)
                } else {
                    Image(systemName: Icon.notes)
                        .font(.muse(13, weight: .medium))
                        .foregroundStyle(theme.textMuted)
                        .frame(width: 16)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(note.title)
                        .font(.muse(isPinned ? 14 : 13.5, weight: isPinned ? .semibold : .medium))
                        .foregroundStyle(theme.textPrimary)
                    Text("Note · \(note.snippet)")
                        .font(.muse(12))
                        .foregroundStyle(theme.textTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Text(note.updatedAt.relativeShort)
                    .font(.muse(11.5))
                    .foregroundStyle(theme.textMuted)
            }
        } action: {
            app.openNotes(select: note.id)
        }
        .contextMenu {
            Button("Open") { app.openNotes(select: note.id) }
            Button("Duplicate") { app.duplicateNote(note.id) }
            MoveToProjectMenu(currentProjectID: note.projectID) { app.moveNote(note.id, to: $0) }
            Divider()
            Button("Delete", role: .destructive) { app.deleteNote(note.id) }
        }
    }

    private func chatRow(_ chat: Chat) -> some View {
        HoverCardRow(theme: theme, radius: 14, padding: EdgeInsets(top: 11, leading: 14, bottom: 11, trailing: 14)) {
            HStack(spacing: 12) {
                Image(systemName: Icon.chat)
                    .font(.muse(13, weight: .medium))
                    .foregroundStyle(theme.accent)
                    .frame(width: 16)
                VStack(alignment: .leading, spacing: 2) {
                    Text(chat.title)
                        .font(.muse(13.5, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    Text("\(chat.messages.count) messages · \(chat.artifacts.count) things made")
                        .font(.muse(12))
                        .foregroundStyle(theme.textTertiary)
                }
                Spacer(minLength: 0)
                Text(chat.updatedAt.relativeShort)
                    .font(.muse(11.5))
                    .foregroundStyle(theme.textMuted)
            }
        } action: {
            app.open(chat: chat.id)
        }
        .contextMenu {
            Button("Open") { app.open(chat: chat.id) }
            Button("Rename…") { app.renameChat(chat.id) }
            MoveToProjectMenu(currentProjectID: chat.projectID) { app.moveChat(chat.id, to: $0) }
            Divider()
            Button("Delete", role: .destructive) { app.deleteChat(chat.id) }
        }
    }

    private func fileRow(_ file: String) -> some View {
        HoverCardRow(theme: theme, radius: 11, padding: EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10)) {
            HStack(spacing: 9) {
                Image(systemName: Icon.file)
                    .font(.muse(12, weight: .medium))
                    .foregroundStyle(theme.textMuted)
                Text(file)
                    .font(.muse(12.5))
                    .foregroundStyle(theme.textPrimary.opacity(0.9))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
        } action: {
            app.openKnowledge(file, in: project.id)
        }
        .contextMenu {
            Button("Open") { app.openKnowledge(file, in: project.id) }
            Button("Show in Finder") { app.revealKnowledge(file, in: project.id) }
            Divider()
            Button("Remove from Project", role: .destructive) { app.removeKnowledge(file, from: project.id) }
        }
        .help("Click to open")
    }

    private func tile(_ systemImage: String, _ tint: Color) -> some View {
        Image(systemName: systemImage)
            .font(.muse(13, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: 34, height: 34)
            .background(RoundedRectangle(cornerRadius: Metric.smallRadius, style: .continuous).fill(tint.opacity(0.16)))
            .overlay(RoundedRectangle(cornerRadius: Metric.smallRadius, style: .continuous).strokeBorder(tint.opacity(0.28), lineWidth: 1))
    }

    // MARK: Composer

    private var composer: some View {
        AskField(
            text: Binding(get: { vm.composer }, set: { vm.composer = $0 }),
            placeholder: "Start a chat here — Muse reads this project's notes and files…",
            theme: theme,
            leadingChip: AnyView(
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(project.color.color)
                        .frame(width: 6, height: 6)
                    Text(project.name)
                        .font(.muse(11.5))
                        .foregroundStyle(theme.isDark ? Color(hex: "C8DEFF") : theme.accent)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule(style: .continuous).fill(project.color.color.opacity(0.14)))
                .overlay(Capsule(style: .continuous).strokeBorder(project.color.color.opacity(0.26), lineWidth: 1))
            )
        ) {
            let prompt = vm.composer
            guard !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, app.allowChatQuery() else { return }
            vm.composer = ""
            app.startChat(with: prompt, projectID: project.id, alreadyAllowed: true)
        }
        .padding(.horizontal, 26)
        .padding(.top, 12)
        .padding(.bottom, 20)
    }

    // MARK: Side panel

    private var sidePanel: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 12) {
                instructionsCard
                knowledgeSection
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 20)
        }
        .scrollIndicators(.never)
        .frame(width: 290)
        .background(theme.cardFill.opacity(0.4))
        .hairline(theme, edge: .leading)
    }

    private var instructionsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: Icon.brand)
                    .font(.muse(12, weight: .medium))
                    .foregroundStyle(theme.accent)
                SectionLabel(text: "Instructions", theme: theme)
                Spacer(minLength: 0)
                PlainIconButton(
                    systemImage: isEditingInstructions ? "checkmark" : Icon.edit,
                    label: isEditingInstructions ? "Save instructions" : "Edit instructions",
                    theme: theme,
                    size: 22
                ) {
                    if isEditingInstructions {
                        vm.setInstructions(instructionsDraft, for: project)
                        app.show(toast: "Instructions saved", systemImage: Icon.brand)
                    }
                    withAnimation(Motion.select) { isEditingInstructions.toggle() }
                }
            }

            if isEditingInstructions {
                TextEditor(text: $instructionsDraft)
                    .font(.muse(12.5))
                    .foregroundStyle(theme.textPrimary)
                    .scrollContentBackground(.hidden)
                    .background(.clear)
                    .frame(height: 120)
            } else {
                Text(project.instructions.isEmpty ? "No instructions yet. Add the assumptions to hold and the tone to write in." : project.instructions)
                    .font(.muse(12.5))
                    .lineSpacing(3)
                    .foregroundStyle(project.instructions.isEmpty ? theme.textMuted : theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(theme, radius: 14, shadow: false)
    }

    private var knowledgeSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                SectionLabel(text: "Knowledge · \(project.knowledgeFiles.count) files", theme: theme)
                Spacer(minLength: 0)
                Button {
                    app.addKnowledge(to: project.id)
                } label: {
                    Image(systemName: Icon.plus)
                        .font(.muse(10, weight: .bold))
                        .foregroundStyle(theme.accent)
                        .frame(width: 22, height: 22)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme.accentWash))
                }
                .buttonStyle(.plain)
                .help("Add a file")
            }
            .padding(.horizontal, 2)
            .padding(.bottom, 2)

            ForEach(project.knowledgeFiles, id: \.self) { file in
                fileRow(file)
            }
        }
    }


}
