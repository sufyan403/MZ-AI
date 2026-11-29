//
//  ChatView.swift
//  MZ-AI-Workspace
//
//  The thread: tool strips the reader can open, cited sources, Save to note
//  on every reply, and a right rail listing what the thread produced.
//

import SwiftUI

struct ChatView: View {
    @Environment(AppModel.self) private var app
    var theme: MuseTheme

    @State private var isRailVisible = true

    private var vm: ChatViewModel { app.chat }
    private var store: WorkspaceStore { app.store }

    var body: some View {
        VStack(spacing: 0) {
            header
            if app.isOffline {
                ConnectivityBanner(monitor: app.network, theme: theme)
            }
            HStack(spacing: 0) {
                thread
                if isRailVisible, let chat = vm.chat, !chat.artifacts.isEmpty || !vm.jumpTargets.isEmpty {
                    ChatRailView(chat: chat, theme: theme)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
        }
        .animation(Motion.panel, value: isRailVisible)
        .onChange(of: app.network.status) { _, status in
            guard status != .offline else { return }
            vm.flushQueue(instructions: app.instructions(for: vm.chat?.projectID))
        }
    }

    // MARK: Header

    private var header: some View {
        ScreenHeader(theme: theme) {
            HStack(spacing: 10) {
                if app.canGoBack {
                    IconButton(systemImage: Icon.chevronLeft, label: "Back", theme: theme, size: 28) { app.goBack() }
                }
                Text(vm.chat?.title ?? "New chat")
                    .font(.muse(13.5, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)

                if let project = vm.project {
                    ProjectChip(project: project, theme: theme) { app.open(project: project.id) }
                }
            }
        } trailing: {
            HStack(spacing: 10) {
                ModelPicker(theme: theme)
                if let chat = vm.chat {
                    ShareMenu(
                        theme: theme,
                        title: chat.title,
                        markdown: MarkdownExport.chat(chat),
                        onCopy: { app.copyChat(chat.id) },
                        onExport: { app.exportChat(chat.id) }
                    )
                    MoreMenu(theme: theme) {
                        Button("Rename…") { app.renameChat(chat.id) }
                        Button(chat.isPinned ? "Unpin" : "Pin") { store.togglePin(chat: chat.id) }
                        MoveToProjectMenu(currentProjectID: chat.projectID) { app.moveChat(chat.id, to: $0) }
                        Divider()
                        Button(isRailVisible ? "Hide Side Panel" : "Show Side Panel") { isRailVisible.toggle() }
                        Button("Export as Markdown…") { app.exportChat(chat.id) }
                        Divider()
                        Button("Delete Chat", role: .destructive) { app.deleteChat(chat.id) }
                    }
                }
            }
        }
    }

    // MARK: Thread

    private var thread: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 20) {
                        if let chat = vm.chat {
                            if chat.messages.isEmpty {
                                EmptyHero(
                                    title: "Ask Muse anything",
                                    message: "Paste a document, describe a problem, or ask for a board to be turned into a note.",
                                    theme: theme,
                                    illustrationWidth: 220
                                )
                                .padding(.top, 40)
                            }
                            ForEach(chat.messages) { message in
                                MessageRow(
                                    message: message,
                                    theme: theme,
                                    onCopy: { vm.copy(message); app.show(toast: "Reply copied", systemImage: Icon.copy) },
                                    onFeedback: { feedback in
                                        let cleared = message.feedback == feedback
                                        vm.setFeedback(feedback, for: message)
                                        if !cleared {
                                            app.show(
                                                toast: feedback == .good ? "Thanks — marked as a good reply" : "Thanks — marked as a poor reply",
                                                systemImage: feedback == .good ? Icon.liked : Icon.disliked
                                            )
                                        }
                                    },
                                    onSaveToNote: {
                                        guard app.requirePro() else { return }
                                        if let note = vm.saveToNote(message) {
                                            app.askForRating()
                                            app.openNotes(select: note.id)
                                            app.show(toast: "Saved to “\(note.title)”", systemImage: Icon.notes)
                                        }
                                    },
                                    onRetry: {
                                        vm.retry(
                                            from: message,
                                            isOffline: app.isOffline,
                                            instructions: app.instructions(for: chat.projectID)
                                        )
                                    }
                                )
                                .id(message.id)
                            }
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.top, 24)
                    .padding(.bottom, 8)
                }
                .scrollIndicators(.never)
                .onChange(of: vm.chat?.messages.last?.text) { _, _ in
                    guard let last = vm.chat?.messages.last else { return }
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
                .onChange(of: vm.scrollTarget) { _, target in
                    guard let target else { return }
                    withAnimation(Motion.panel) { proxy.scrollTo(target, anchor: .top) }
                    vm.scrollTarget = nil
                }
            }

            composer
        }
        .frame(maxWidth: .infinity)
    }

    private var composer: some View {
        ComposerView(
            text: Binding(get: { vm.draft }, set: { vm.draft = $0 }),
            placeholder: "Reply, or ask for the rollback checklist as a note…",
            theme: theme,
            isLarge: false,
            isStreaming: vm.isStreaming,
            isOffline: app.isOffline,
            showsImageButton: true,
            attachments: vm.attachments,
            onSend: {
                app.withFileConsent(for: vm.attachments) {
                    vm.sendDraft(
                        isOffline: app.isOffline,
                        instructions: app.instructions(for: vm.chat?.projectID)
                    )
                }
            },
            onStop: { vm.stop() },
            onAttach: { app.attach(to: .chat) },
            onAttachImage: { app.attach(imagesOnly: true, to: .chat) },
            onDictate: { app.dictate() },
            onRemoveAttachment: { vm.removeAttachment($0) },
            onDropFiles: { app.add(app.importAttachments($0), to: .chat) }
        )
        .padding(.horizontal, 28)
        .padding(.top, 10)
        .padding(.bottom, 20)
    }
}

// MARK: - Message

struct MessageRow: View {
    var message: Message
    var theme: MuseTheme
    var onCopy: () -> Void
    var onFeedback: (MessageFeedback) -> Void = { _ in }
    var onSaveToNote: () -> Void
    var onRetry: () -> Void

    @State private var hovering = false
    @State private var isToolExpanded = false

    var body: some View {
        Group {
            if message.role == .user {
                userBubble
            } else {
                assistantReply
            }
        }
        .frame(maxWidth: .infinity, alignment: message.role == .user ? .trailing : .leading)
        .onHover { value in withAnimation(Motion.hover) { hovering = value } }
    }

    private var userBubble: some View {
        VStack(alignment: .trailing, spacing: 8) {
            if let files = message.attachments, !files.isEmpty {
                HStack(spacing: 8) {
                    ForEach(files) { file in
                        AttachmentChip(attachment: file, theme: theme)
                    }
                }
            }
            userText
        }
    }

    private var userText: some View {
        Text(message.text)
            .font(.muse(14.5))
            .lineSpacing(3)
            .foregroundStyle(theme.isDark ? Color(hex: "EAF2FF") : theme.textPrimary)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: 460, alignment: .leading)
            .background(
                UnevenRoundedRectangle(
                    cornerRadii: RectangleCornerRadii(topLeading: 18, bottomLeading: 18, bottomTrailing: 6, topTrailing: 18),
                    style: .continuous
                )
                .fill(theme.accent.opacity(0.16))
            )
            .overlay(
                UnevenRoundedRectangle(
                    cornerRadii: RectangleCornerRadii(topLeading: 18, bottomLeading: 18, bottomTrailing: 6, topTrailing: 18),
                    style: .continuous
                )
                .strokeBorder(theme.accent.opacity(0.28), lineWidth: 1)
            )
            .textSelection(.enabled)
    }

    private var assistantReply: some View {
        HStack(alignment: .top, spacing: 12) {
            BrandMark(theme: theme, size: 28)

            VStack(alignment: .leading, spacing: 12) {
                if let toolRun = message.toolRun {
                    toolStrip(toolRun)
                }

                if let failure = message.failureReason {
                    failureRow(failure)
                } else {
                    replyBody
                }

                ForEach(message.sources) { source in
                    sourceRow(source)
                }

                if !message.isStreaming && message.failureReason == nil {
                    actions
                        .opacity(hovering ? 1 : 0.55)
                }
            }
        }
    }

    private var replyBody: some View {
        HStack(alignment: .bottom, spacing: 3) {
            Text(Self.rendered(message.text))
                .font(.muse(14.5))
                .lineSpacing(5)
                .foregroundStyle(theme.textPrimary.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            if message.isStreaming {
                StreamingCaret(color: theme.accent)
                    .padding(.bottom, 3)
            }
        }
    }

    /// Inline Markdown (bold, italic, code, links) with line breaks kept.
    static func rendered(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }

    private func toolLabel(_ toolRun: ToolRun) -> String {
        guard toolRun.duration > 0 else { return toolRun.summary }
        return toolRun.summary + " · " + String(format: "%.1fs", toolRun.duration)
    }

    private func toolStrip(_ toolRun: ToolRun) -> some View {
        Button {
            withAnimation(Motion.select) { isToolExpanded.toggle() }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: toolRun.systemImage)
                        .font(.muse(11, weight: .medium))
                        .foregroundStyle(theme.accent)
                    Text(toolLabel(toolRun))
                        .font(.muse(12))
                        .foregroundStyle(theme.textSecondary)
                    Image(systemName: Icon.chevronRight)
                        .font(.muse(9, weight: .bold))
                        .foregroundStyle(theme.textMuted)
                        .rotationEffect(.degrees(isToolExpanded ? 90 : 0))
                }
                if isToolExpanded {
                    Text(toolRun.detail.isEmpty ? "Muse read the files attached to this project before answering." : toolRun.detail)
                        .font(.muse(12))
                        .foregroundStyle(theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .glassCard(theme, radius: Metric.smallRadius, shadow: false)
        }
        .buttonStyle(.plain)
    }

    private func sourceRow(_ source: SourceRef) -> some View {
        HStack(spacing: 9) {
            Image(systemName: Icon.file)
                .font(.muse(12, weight: .medium))
                .foregroundStyle(theme.accent)
            Text(source.title)
                .font(.muse(12.5, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
            Text("· \(source.detail)")
                .font(.muse(12.5))
                .foregroundStyle(theme.textTertiary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .glassCard(theme, radius: Metric.controlRadius, shadow: false)
    }

    private func failureRow(_ reason: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: Icon.offline)
                .font(.muse(12, weight: .medium))
                .foregroundStyle(Color(hex: "F0796B"))
            Text(reason)
                .font(.muse(13))
                .foregroundStyle(theme.textSecondary)
            Button("Try again", action: onRetry)
                .buttonStyle(.plain)
                .font(.muse(13, weight: .semibold))
                .foregroundStyle(theme.accent)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .glassCard(theme, radius: Metric.controlRadius, shadow: false)
    }

    private var actions: some View {
        HStack(spacing: 6) {
            IconButton(systemImage: Icon.copy, label: "Copy reply", theme: theme, size: 30, bordered: false, action: onCopy)
            IconButton(
                systemImage: message.feedback == .good ? Icon.liked + ".fill" : Icon.liked,
                label: message.feedback == .good ? "Marked good — click to clear" : "Good reply",
                theme: theme,
                size: 30,
                bordered: false,
                tint: message.feedback == .good ? theme.accent : nil
            ) { onFeedback(.good) }
            IconButton(
                systemImage: message.feedback == .poor ? Icon.disliked + ".fill" : Icon.disliked,
                label: message.feedback == .poor ? "Marked poor — click to clear" : "Poor reply",
                theme: theme,
                size: 30,
                bordered: false,
                tint: message.feedback == .poor ? Color(hex: "F0796B") : nil
            ) { onFeedback(.poor) }

            Button(action: onSaveToNote) {
                HStack(spacing: 6) {
                    Image(systemName: Icon.notes).font(.muse(11, weight: .medium))
                    Text("Save to note").font(.muse(12.5, weight: .medium))
                }
                .foregroundStyle(theme.isDark ? Color(hex: "C8DEFF") : theme.accent)
                .padding(.horizontal, 11)
                .frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.accentWash))
            }
            .buttonStyle(.plain)

            Button(action: onRetry) {
                HStack(spacing: 6) {
                    Image(systemName: Icon.retry).font(.muse(11, weight: .medium))
                    Text("Retry").font(.muse(12.5))
                }
                .foregroundStyle(theme.textSecondary)
                .padding(.horizontal, 11)
                .frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.cardFill))
            }
            .buttonStyle(.plain)
        }
        .animation(Motion.hover, value: hovering)
    }
}

// MARK: - Right rail

struct ChatRailView: View {
    @Environment(AppModel.self) private var app
    var chat: Chat
    var theme: MuseTheme

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 10) {
                if !chat.artifacts.isEmpty {
                    SectionLabel(text: "From this chat", theme: theme)
                    ForEach(chat.artifacts) { artifact in
                        artifactCard(artifact)
                    }
                }

                if !chat.messages.filter({ $0.role == .user }).isEmpty {
                    SectionLabel(text: "Jump to", theme: theme)
                        .padding(.top, 10)
                    ForEach(chat.messages.filter { $0.role == .user }) { message in
                        HoverCardRow(theme: theme, radius: 9, padding: EdgeInsets(top: 7, leading: 10, bottom: 7, trailing: 10)) {
                            Text(message.text)
                                .font(.muse(12.5))
                                .foregroundStyle(theme.textSecondary)
                                .lineLimit(1)
                        } action: {
                            app.chat.jump(to: message)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 20)
        }
        .scrollIndicators(.never)
        .frame(width: Metric.rightRailWidth)
        .background(theme.cardFill.opacity(0.4))
        .hairline(theme, edge: .leading)
    }

    private func artifactCard(_ artifact: ChatArtifact) -> some View {
        HoverCardRow(theme: theme, radius: 13, padding: EdgeInsets(top: 11, leading: 12, bottom: 11, trailing: 12)) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    Image(systemName: icon(for: artifact.kind))
                        .font(.muse(11, weight: .medium))
                        .foregroundStyle(theme.accent)
                    Text(artifact.title)
                        .font(.muse(12.5, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                }
                Text(artifact.detail)
                    .font(.muse(11.5))
                    .foregroundStyle(theme.textTertiary)
                    .lineLimit(2)
            }
        } action: {
            open(artifact)
        }
    }

    private func icon(for kind: ChatArtifact.Kind) -> String {
        switch kind {
        case .note: Icon.notes
        case .board: Icon.board
        case .file: Icon.file
        }
    }

    private func open(_ artifact: ChatArtifact) {
        switch artifact.kind {
        case .note:
            if let note = app.store.notes.first(where: { $0.title == artifact.title }) {
                app.openNotes(select: note.id)
            } else {
                app.openNotes()
            }
        case .board:
            if let board = app.store.boards.first(where: { $0.title == artifact.title }) {
                app.open(board: board.id)
            }
        case .file:
            app.openFiles(for: chat.projectID)
        }
    }
}

/// The small project tag shown next to a thread title.
struct ProjectChip: View {
    var project: Project
    var theme: MuseTheme
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(project.color.color)
                    .frame(width: 6, height: 6)
                Text(project.name)
                    .font(.muse(11.5))
                    .foregroundStyle(theme.textSecondary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule(style: .continuous).fill(theme.cardFill))
            .overlay(Capsule(style: .continuous).strokeBorder(theme.cardStroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
