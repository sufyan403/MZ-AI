//
//  ProjectsView.swift
//  MZ-AI-Workspace
//
//  Projects are the container — each one holds chats, boards and notes
//  together, with the pinned project surfaced at the top.
//

import SwiftUI

struct ProjectsView: View {
    @Environment(AppModel.self) private var app
    var theme: MuseTheme

    private var vm: ProjectsViewModel { app.projects }

    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 16) {
                    filters
                    if let pinned = vm.pinned, vm.filter == .all {
                        PinnedProjectCard(project: pinned, theme: theme)
                    }
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(vm.grid) { project in
                            ProjectCard(project: project, theme: theme)
                        }
                    }
                    if vm.projects.isEmpty {
                        if app.store.projects.isEmpty {
                            EmptyHero(
                                title: "No projects yet",
                                message: "A project keeps related chats, boards and notes together — with instructions Muse follows and files it can read.",
                                theme: theme,
                                primary: .init(title: "New project", systemImage: Icon.plus) {
                                    app.presentNewProject()
                                }
                            )
                            .padding(.top, 30)
                        } else {
                            EmptyStateView(
                                systemImage: Icon.projects,
                                title: "Nothing in \(vm.filter.title)",
                                message: "Try another filter above.",
                                theme: theme
                            )
                            .padding(.top, 40)
                        }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 24)
                .padding(.bottom, 26)
            }
            .scrollIndicators(.never)
        }
    }

    private var header: some View {
        ScreenHeader(theme: theme) {
            HStack(spacing: 12) {
                Text("Projects")
                    .font(.muse(13.5, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Text("Chats, boards and notes, kept together")
                    .font(.muse(12.5))
                    .foregroundStyle(theme.textTertiary)
                    .lineLimit(1)
            }
        } trailing: {
            HStack(spacing: 10) {
                AccentButton(
                    title: "New project",
                    systemImage: Icon.plus,
                    theme: theme,
                    height: 32,
                    fullWidth: false,
                    radius: 9
                ) {
                    app.presentNewProject()
                }
            }
        }
    }

    private var filters: some View {
        HStack(spacing: 8) {
            ForEach(ProjectFilter.allCases) { filter in
                ChipButton(title: filter.title, isSelected: vm.filter == filter, theme: theme, height: 32) {
                    withAnimation(Motion.select) { vm.filter = filter }
                }
            }
            Spacer(minLength: 0)
            Text("Sorted by last activity")
                .font(.muse(12))
                .foregroundStyle(theme.textTertiary)
        }
    }
}

// MARK: - Cards

struct PinnedProjectCard: View {
    @Environment(AppModel.self) private var app
    var project: Project
    var theme: MuseTheme

    private var vm: ProjectsViewModel { app.projects }

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(project.color.color)
                        .frame(width: 10, height: 10)
                    SectionLabel(text: "Pinned project", theme: theme)
                }
                .padding(.bottom, 8)

                Text(project.name)
                    .font(.muse(19, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Text(project.blurb)
                    .font(.muse(13.5))
                    .lineSpacing(2)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)

                HStack(spacing: 16) {
                    let counts = vm.counts(for: project)
                    stat(Icon.chat, "\(counts.chats) chats")
                    stat(Icon.board, "\(counts.boards) boards")
                    stat(Icon.notes, "\(counts.notes) notes")
                }
                .padding(.vertical, 14)

                Spacer(minLength: 0)

                HStack(spacing: 12) {
                    AccentButton(
                        title: "Open project",
                        systemImage: nil,
                        theme: theme,
                        height: 34,
                        fullWidth: false,
                        radius: 11
                    ) { app.open(project: project.id) }

                    Text("Updated \(project.updatedAt.relativeShort)")
                        .font(.muse(12))
                        .foregroundStyle(theme.textTertiary)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                SectionLabel(text: "Recent in here", theme: theme)
                    .padding(.leading, 2)
                    .padding(.bottom, 2)

                ForEach(vm.chats(in: project).prefix(1)) { chat in
                    recentRow(Icon.chat, chat.title, chat.updatedAt.relativeShort, theme.accent) {
                        app.open(chat: chat.id)
                    }
                }
                ForEach(vm.boards(in: project).prefix(1)) { board in
                    recentRow(Icon.board, board.title, board.updatedAt.relativeShort, board.accent) {
                        app.open(board: board.id)
                    }
                }
                ForEach(vm.notes(in: project).prefix(1)) { note in
                    recentRow(Icon.notes, note.title, note.updatedAt.relativeShort, note.color) {
                        app.openNotes(select: note.id)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(width: 330)
        }
        .padding(20)
        .frame(height: 232)
        .glassCard(theme)
    }

    private func stat(_ systemImage: String, _ label: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.muse(11, weight: .medium))
                .foregroundStyle(theme.textMuted)
            Text(label)
                .font(.muse(12.5))
                .foregroundStyle(theme.textSecondary)
        }
    }

    private func recentRow(_ systemImage: String, _ title: String, _ when: String, _ tint: Color, action: @escaping () -> Void) -> some View {
        HoverCardRow(theme: theme, radius: Metric.controlRadius, padding: EdgeInsets(top: 9, leading: 11, bottom: 9, trailing: 11)) {
            HStack(spacing: 9) {
                Image(systemName: systemImage)
                    .font(.muse(11.5, weight: .medium))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.muse(12.5))
                    .foregroundStyle(theme.textPrimary.opacity(0.9))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(when)
                    .font(.muse(11))
                    .foregroundStyle(theme.textMuted)
            }
        } action: { action() }
    }
}

struct ProjectCard: View {
    @Environment(AppModel.self) private var app
    var project: Project
    var theme: MuseTheme

    @State private var hovering = false

    private var vm: ProjectsViewModel { app.projects }

    var body: some View {
        Button {
            app.open(project: project.id)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 9) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(project.color.color)
                        .frame(width: 10, height: 10)
                    Text(project.name)
                        .font(.muse(14.5, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.bottom, 8)

                Text(project.blurb)
                    .font(.muse(12.5))
                    .lineSpacing(2)
                    .foregroundStyle(theme.textTertiary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 10)

                HStack(spacing: 13) {
                    let counts = vm.counts(for: project)
                    stat(Icon.chat, counts.chats)
                    stat(Icon.board, counts.boards)
                    stat(Icon.notes, counts.notes)
                    Spacer(minLength: 0)
                    Text(project.updatedAt.relativeShort)
                        .font(.muse(11))
                        .foregroundStyle(theme.textMuted)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .frame(height: 150, alignment: .topLeading)
            .glassCard(theme, radius: 20, fill: hovering ? theme.cardFillHover : theme.cardFill, shadow: hovering)
            .scaleEffect(hovering ? 1.008 : 1)
        }
        .buttonStyle(.plain)
        .onHover { value in withAnimation(Motion.hover) { hovering = value } }
        .contextMenu {
            Button("Open") { app.open(project: project.id) }
            Button(project.isPinned ? "Unpin" : "Pin") { vm.togglePin(project) }
            Button("Settings…") { app.editProject(project.id) }
            Divider()
            Button(project.isArchived ? "Restore from Archive" : "Archive") { app.toggleArchive(project.id) }
            Button("Delete", role: .destructive) { app.deleteProject(project.id) }
        }
    }

    private func stat(_ systemImage: String, _ value: Int) -> some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage)
                .font(.muse(10.5, weight: .medium))
                .foregroundStyle(theme.textMuted)
            Text("\(value)")
                .font(.muse(11.5))
                .foregroundStyle(theme.textSecondary)
                .monospacedDigit()
        }
    }
}
