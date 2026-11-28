//
//  HomeView.swift
//  MZ-AI-Workspace
//
//  Widget-led, like a macOS widget board: greeting, composer, suggestion
//  chips, then glass cards — Workspace, Quick actions, Notes, Recent boards,
//  What's new.
//

import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var app
    var theme: MuseTheme

    private var home: HomeViewModel { app.home }
    private var store: WorkspaceStore { app.store }

    @State private var isActivityPresented = false

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 16) {
                    greeting
                    ComposerView(
                        text: Binding(get: { home.composer }, set: { home.composer = $0 }),
                        placeholder: "Ask anything, or paste a document…",
                        theme: theme,
                        isLarge: true,
                        isOffline: app.isOffline,
                        attachments: home.attachments,
                        onSend: { app.sendHomeComposer() },
                        onAttach: { app.attach(to: .home) },
                        onAttachImage: { app.attach(imagesOnly: true, to: .home) },
                        onDictate: { app.dictate() },
                        onRemoveAttachment: { home.removeAttachment($0) },
                        onDropFiles: { app.add(app.importAttachments($0), to: .home) }
                    )
                    chips
                    widgets
                }
                .padding(.horizontal, 32)
                .padding(.top, 26)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.never)
        }
    }

    // MARK: Header

    private var header: some View {
        ScreenHeader(theme: theme) {
            HStack(spacing: 12) {
                Text("Home")
                    .font(.muse(13.5, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Text("Chats, boards and notes in one place")
                    .font(.muse(12.5))
                    .foregroundStyle(theme.textTertiary)
                    .lineLimit(1)
            }
        } trailing: {
            HStack(spacing: 10) {
                ModelPicker(theme: theme)
                IconButton(systemImage: Icon.bell, label: "Notifications", theme: theme) {
                    isActivityPresented.toggle()
                }
                .overlay(alignment: .topTrailing) {
                    if app.unreadActivityCount > 0 {
                        Circle()
                            .fill(theme.accent)
                            .frame(width: 8, height: 8)
                            .overlay(Circle().strokeBorder(theme.windowFill, lineWidth: 1.5))
                            .offset(x: 2, y: -2)
                            .allowsHitTesting(false)
                    }
                }
                .popover(isPresented: $isActivityPresented, arrowEdge: .bottom) {
                    ActivityPopover(theme: theme) { isActivityPresented = false }
                }
                .onChange(of: isActivityPresented) { _, shown in
                    if !shown { app.markActivitySeen() }
                }
                IconButton(
                    systemImage: app.isEditingWidgets ? "checkmark" : Icon.widgets,
                    label: app.isEditingWidgets ? "Done editing widgets" : "Edit widgets",
                    theme: theme,
                    tint: app.isEditingWidgets ? theme.accent : nil
                ) {
                    withAnimation(Motion.select) { app.isEditingWidgets.toggle() }
                }
            }
        }
    }

    private var greeting: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(home.greeting)
                .font(.museDisplay(38))
                .foregroundStyle(theme.textPrimary)
                .kerning(-0.8)
            Text(home.subtitle)
                .font(.muse(15))
                .foregroundStyle(theme.textSecondary)
        }
    }

    private var chips: some View {
        HStack(spacing: 8) {
            ForEach(home.chips, id: \.self) { chip in
                ChipButton(title: chip, isSelected: home.selectedChip == chip, theme: theme) {
                    home.pick(chip: chip)
                }
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Widgets

    private var widgets: some View {
        VStack(spacing: 16) {
            if app.isEditingWidgets {
                editBar
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if app.isVisible(.workspace) || app.isVisible(.quickActions) {
                HStack(alignment: .top, spacing: 16) {
                    if app.isVisible(.workspace) {
                        editable(.workspace) { workspaceWidget }
                            .frame(maxWidth: .infinity)
                    }
                    if app.isVisible(.quickActions) {
                        editable(.quickActions) { quickActionsWidget }
                            .frame(width: app.isVisible(.workspace) ? 268 : nil)
                            .frame(maxWidth: app.isVisible(.workspace) ? nil : .infinity)
                    }
                }
                .frame(height: 212)
            }

            if app.isVisible(.notes) || app.isVisible(.recentBoards) || app.isVisible(.whatsNew) {
                HStack(alignment: .top, spacing: 16) {
                    if app.isVisible(.notes) { editable(.notes) { notesWidget } }
                    if app.isVisible(.recentBoards) { editable(.recentBoards) { recentBoardsWidget } }
                    if app.isVisible(.whatsNew) { editable(.whatsNew) { whatsNewWidget } }
                }
                .frame(height: 206)
            }

            if HomeWidget.allCases.allSatisfy({ !app.isVisible($0) }) && !app.isEditingWidgets {
                EmptyStateView(
                    systemImage: Icon.widgets,
                    title: "All widgets are hidden",
                    message: "Use Edit widgets in the header to bring them back.",
                    theme: theme
                )
                .padding(.top, 30)
            }
        }
        .animation(Motion.select, value: app.hiddenWidgets)
    }

    /// While editing, each widget gets a dashed outline and a remove badge.
    private func editable<Content: View>(_ widget: HomeWidget, @ViewBuilder content: () -> Content) -> some View {
        content()
            .overlay {
                if app.isEditingWidgets {
                    RoundedRectangle(cornerRadius: Metric.cardRadius, style: .continuous)
                        .strokeBorder(theme.accent.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .topLeading) {
                if app.isEditingWidgets {
                    Button {
                        app.setWidget(widget, hidden: true)
                    } label: {
                        Image(systemName: Icon.minus)
                            .font(.muse(10, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(Color(hex: "F0796B")))
                            .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                    }
                    .buttonStyle(.plain)
                    .help("Hide \(widget.title)")
                    .offset(x: -7, y: -7)
                    .transition(.scale.combined(with: .opacity))
                }
            }
    }

    private var editBar: some View {
        HStack(spacing: 8) {
            Image(systemName: Icon.widgets)
                .font(.muse(12, weight: .medium))
                .foregroundStyle(theme.accent)
            let hidden = HomeWidget.allCases.filter { !app.isVisible($0) }
            if hidden.isEmpty {
                Text("Every widget is showing. Use – to hide one.")
                    .font(.muse(12.5))
                    .foregroundStyle(theme.textSecondary)
            } else {
                Text("Hidden:")
                    .font(.muse(12.5))
                    .foregroundStyle(theme.textSecondary)
                ForEach(hidden) { widget in
                    ChipButton(title: "+ \(widget.title)", isSelected: false, theme: theme, height: 28) {
                        app.setWidget(widget, hidden: false)
                    }
                }
            }
            Spacer(minLength: 0)
            AccentButton(title: "Done", systemImage: nil, theme: theme, height: 30, fullWidth: false, radius: 9) {
                withAnimation(Motion.select) { app.isEditingWidgets = false }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassCard(theme, radius: 16, shadow: false)
    }

    private var workspaceWidget: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 0) {
                SectionLabel(text: "Workspace", theme: theme)
                    .padding(.bottom, 10)

                if let board = home.featuredBoard {
                    Text(board.title)
                        .font(.muse(17, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                    Text(boardBlurb(board))
                        .font(.muse(13.5))
                        .foregroundStyle(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 6)

                    Spacer(minLength: 10)

                    HStack(spacing: 12) {
                        AccentButton(
                            title: "Open board",
                            systemImage: nil,
                            theme: theme,
                            height: 34,
                            fullWidth: false,
                            radius: 11
                        ) { app.open(board: board.id) }

                    }
                } else {
                    EmptyStateView(
                        systemImage: Icon.board,
                        title: "No boards yet",
                        message: "Start one and Muse will read it for you.",
                        theme: theme
                    )
                }
            }

            if let board = home.featuredBoard {
                BoardThumbnail(board: board, theme: theme)
                    .frame(width: 186)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .glassCard(theme)
    }

    private func boardBlurb(_ board: Board) -> String {
        let themes = board.summary?.themes.count ?? 0
        if themes > 0 {
            return "\(board.stickyCount) stickies, \(themes) clusters. Muse grouped them into themes while you were away."
        }
        return "\(board.stickyCount) stickies. Ask Muse to group them into themes."
    }

    private var quickActionsWidget: some View {
        VStack(alignment: .leading, spacing: 5) {
            SectionLabel(text: "Quick actions", theme: theme)
                .padding(.leading, 4)
                .padding(.bottom, 4)

            quickAction("New board", Icon.board) { app.newBoard() }
            quickAction("New note", Icon.notes) { app.newNote() }
            quickAction("Chat → note", Icon.convert) {
                guard app.requirePro() else { return }
                if let chat = store.chats.first(where: { !$0.messages.isEmpty }),
                   let reply = chat.messages.last(where: { $0.role == .assistant }) {
                    let note = store.makeNote(from: reply, in: chat)
                    app.openNotes(select: note.id)
                    app.show(toast: "Saved to a new note", systemImage: Icon.notes)
                    app.askForRating()
                } else {
                    app.show(toast: "Start a chat first", systemImage: Icon.chat)
                }
            }
            quickAction("Summarise a document", Icon.summarise) {
                app.summariseDocument()
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 18)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .glassCard(theme)
    }

    private func quickAction(_ title: String, _ systemImage: String, action: @escaping () -> Void) -> some View {
        NavRow(
            title: title,
            systemImage: systemImage,
            isSelected: false,
            theme: theme,
            height: 36,
            iconSize: 13,
            font: .muse(13),
            action: action
        )
    }

    private var notesWidget: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                SectionLabel(text: "Notes", theme: theme)
                Spacer(minLength: 0)
                Button { app.newNote() } label: {
                    Image(systemName: Icon.plus)
                        .font(.muse(11, weight: .bold))
                        .foregroundStyle(theme.accent)
                        .frame(width: 22, height: 22)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.accentWash))
                }
                .buttonStyle(.plain)
                .help("New note")
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 4)

            ForEach(home.recentNotes) { note in
                HoverCardRow(theme: theme, isSelected: note.id == home.recentNotes.first?.id, radius: Metric.smallRadius) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(note.title)
                            .font(.muse(13, weight: .medium))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                        Text("\(note.originLabel) · \(note.updatedAt.relativeShort)")
                            .font(.muse(11.5))
                            .foregroundStyle(theme.textTertiary)
                            .lineLimit(1)
                    }
                } action: {
                    app.openNotes(select: note.id)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassCard(theme)
    }

    private var recentBoardsWidget: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionLabel(text: "Recent boards", theme: theme)
                .padding(.leading, 4)
                .padding(.bottom, 6)

            ForEach(home.recentBoards) { board in
                HoverCardRow(theme: theme, radius: Metric.smallRadius, padding: EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10)) {
                    HStack(spacing: 9) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(board.accent)
                            .frame(width: 18, height: 14)
                        Text(board.title)
                            .font(.muse(13))
                            .foregroundStyle(theme.textPrimary.opacity(0.9))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                } action: {
                    app.open(board: board.id)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassCard(theme)
    }

    private var whatsNewWidget: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("WHAT'S NEW")
                .font(.muse(11, weight: .semibold))
                .tracking(0.9)
                .foregroundStyle(theme.violet)
                .padding(.bottom, 10)

            Text("Boards become notes")
                .font(.muse(15, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .padding(.bottom, 6)

            Text("Muse reads a board, clusters the stickies and writes the summary into a note.")
                .font(.muse(13))
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 8)

            Button {
                if let board = store.recentBoards.first {
                    app.open(board: board.id)
                }
            } label: {
                HStack(spacing: 5) {
                    Text("See how").font(.muse(12.5, weight: .semibold))
                    Image(systemName: Icon.chevronRight).font(.muse(9, weight: .bold))
                }
                .foregroundStyle(theme.violet)
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassCard(theme, fill: theme.violet.opacity(0.10), stroke: theme.violet.opacity(0.22))
    }
}

/// The bell's list: what changed most recently across the workspace.
struct ActivityPopover: View {
    @Environment(AppModel.self) private var app
    var theme: MuseTheme
    var onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Activity")
                    .font(.muse(14, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Spacer(minLength: 0)
                if app.unreadActivityCount > 0 {
                    Button("Mark all read") { app.markActivitySeen() }
                        .buttonStyle(.plain)
                        .font(.muse(12, weight: .medium))
                        .foregroundStyle(theme.accent)
                }
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 4)

            if app.activity.isEmpty {
                Text("Nothing yet — start a chat, board or note.")
                    .font(.muse(12.5))
                    .foregroundStyle(theme.textTertiary)
                    .padding(6)
            }

            ForEach(app.activity) { item in
                HoverCardRow(theme: theme, radius: Metric.smallRadius, padding: EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10)) {
                    HStack(spacing: 10) {
                        Image(systemName: item.systemImage)
                            .font(.muse(12, weight: .medium))
                            .foregroundStyle(theme.accent)
                            .frame(width: 16)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.title)
                                .font(.muse(13, weight: .medium))
                                .foregroundStyle(theme.textPrimary)
                                .lineLimit(1)
                            Text("\(item.detail) · \(item.date.relativeShort)")
                                .font(.muse(11.5))
                                .foregroundStyle(theme.textTertiary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        if item.date > app.activitySeenAt {
                            LiveDot(color: theme.accent, size: 6)
                        }
                    }
                } action: {
                    onClose()
                    app.open(item)
                }
            }
        }
        .padding(12)
        .frame(width: 340)
        .background(theme.popoverFill)
    }
}

/// The mini board preview on the Home widget: dotted ground, tilted stickies.
struct BoardThumbnail: View {
    var board: Board
    var theme: MuseTheme

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(theme.canvasFill)
                DottedGround(theme: theme, spacing: 12)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                ForEach(Array(board.items.filter { $0.kind == .sticky }.prefix(4).enumerated()), id: \.element.id) { index, item in
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(item.color.paper)
                        .frame(width: 52, height: 42)
                        .rotationEffect(.degrees(item.rotation))
                        .shadow(color: .black.opacity(0.35), radius: 5, y: 3)
                        .position(
                            x: 40 + CGFloat(index % 2) * 60,
                            y: 38 + CGFloat(index / 2) * 60
                        )
                }

                if let themes = board.summary?.themes.count, themes > 0 {
                    Text("\(themes) themes")
                        .font(.muse(10, weight: .semibold))
                        .foregroundStyle(theme.onAccent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme.accent.opacity(0.9)))
                        .position(x: proxy.size.width - 46, y: 22)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(theme.cardStroke, lineWidth: 1)
            )
        }
    }
}

/// The dotted canvas ground used by boards and previews.
struct DottedGround: View {
    var theme: MuseTheme
    var spacing: CGFloat = 26

    var body: some View {
        Canvas { context, size in
            let dot = CGSize(width: 1.6, height: 1.6)
            var y: CGFloat = spacing / 2
            while y < size.height {
                var x: CGFloat = spacing / 2
                while x < size.width {
                    context.fill(
                        Path(ellipseIn: CGRect(origin: CGPoint(x: x, y: y), size: dot)),
                        with: .color(theme.canvasDot)
                    )
                    x += spacing
                }
                y += spacing
            }
        }
        .drawingGroup()
    }
}

extension Date {
    /// "now", "10 min ago", "yesterday", "3 Nov" — the design's time language.
    var relativeShort: String {
        let seconds = -timeIntervalSinceNow
        if seconds < 60 { return "now" }
        if seconds < 3_600 { return "\(Int(seconds / 60)) min ago" }
        if Calendar.current.isDateInToday(self) { return "\(Int(seconds / 3_600))h ago" }
        if Calendar.current.isDateInYesterday(self) { return "yesterday" }
        if seconds < 604_800 {
            return formatted(.dateTime.weekday(.wide))
        }
        return formatted(.dateTime.day().month(.abbreviated))
    }
}
