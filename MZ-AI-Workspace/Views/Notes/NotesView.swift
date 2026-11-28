//
//  NotesView.swift
//  MZ-AI-Workspace
//
//  Notes is the written half of the app — chats and boards both collapse
//  into a note you can keep. List on the left, editor on the right.
//

import SwiftUI

struct NotesView: View {
    @Environment(AppModel.self) private var app
    var theme: MuseTheme

    private var vm: NotesViewModel { app.notes }

    var body: some View {
        HStack(spacing: 0) {
            list
            editor
        }
    }

    // MARK: List

    private var list: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("Notes")
                    .font(.muse(16, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Spacer(minLength: 0)
                AccentButton(title: "New", systemImage: Icon.plus, theme: theme, height: 32, fullWidth: false, radius: Metric.smallRadius) {
                    app.newNote()
                }
            }
            .padding(.horizontal, 4)

            SearchField(
                text: Binding(get: { vm.search }, set: { vm.search = $0 }),
                placeholder: "Search notes",
                theme: theme,
                height: 36
            )

            HStack(spacing: 6) {
                ForEach(NoteFilter.allCases) { filter in
                    ChipButton(title: filter.title, isSelected: vm.filter == filter, theme: theme, height: 26) {
                        withAnimation(Motion.select) { vm.filter = filter }
                    }
                }
                Spacer(minLength: 0)
            }

            if !vm.allTags.isEmpty {
                tagStrip
            }

            ScrollView(.vertical) {
                LazyVStack(spacing: 6) {
                    ForEach(vm.notes) { note in
                        noteRow(note)
                    }
                    if vm.notes.isEmpty {
                        Text(vm.tagFilter.map { "No notes tagged #\($0)." } ?? (app.store.notes.isEmpty ? "Your notes will appear here." : "No notes match."))
                            .font(.muse(12.5))
                            .foregroundStyle(theme.textTertiary)
                            .padding(.top, 20)
                    }
                }
            }
            .scrollIndicators(.never)
        }
        .padding(.horizontal, 12)
        .padding(.top, 34)
        .padding(.bottom, 14)
        .frame(width: Metric.notesListWidth)
        .background(theme.railFill)
        .hairline(theme, edge: .trailing)
    }

    private func noteRow(_ note: Note) -> some View {
        HoverCardRow(
            theme: theme,
            isSelected: vm.selected?.id == note.id,
            radius: Metric.controlRadius,
            padding: EdgeInsets(top: 11, leading: 12, bottom: 11, trailing: 12)
        ) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(note.color)
                        .frame(width: 7, height: 7)
                    Text(note.title)
                        .font(.muse(13.5, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                }
                Text(note.snippet)
                    .font(.muse(12))
                    .foregroundStyle(theme.textTertiary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if !note.tags.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(note.tags.prefix(3), id: \.self) { tag in
                            Text("#\(tag)")
                                .font(.muse(10.5, weight: .medium))
                                .foregroundStyle(vm.tagFilter == tag ? theme.onAccent : (theme.isDark ? Color(hex: "C8DEFF") : theme.accent))
                                .lineLimit(1)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule(style: .continuous).fill(vm.tagFilter == tag ? theme.accent : theme.accentWash))
                        }
                        if note.tags.count > 3 {
                            Text("+\(note.tags.count - 3)")
                                .font(.muse(10.5))
                                .foregroundStyle(theme.textMuted)
                        }
                    }
                    .padding(.top, 1)
                }
                Text("\(note.originLabel) · \(note.updatedAt.relativeShort)")
                    .font(.muse(11))
                    .foregroundStyle(theme.textMuted)
            }
        } action: {
            withAnimation(Motion.select) { vm.select(note.id) }
        }
        .contextMenu {
            Button("Duplicate") { app.duplicateNote(note.id) }
            MoveToProjectMenu(currentProjectID: note.projectID) { app.moveNote(note.id, to: $0) }
            Divider()
            Button("Add Tag…") { app.addTag(to: note.id) }
            if !note.tags.isEmpty {
                Menu("Remove Tag") {
                    ForEach(note.tags, id: \.self) { tag in
                        Button("#\(tag)") { vm.removeTag(tag, from: note.id) }
                    }
                }
            }
            Divider()
            Button("Copy Body") { Pasteboard.copy(note.body) }
            Button("Copy as Markdown") { app.copyNote(note.id) }
            Button("Export as Markdown…") { app.exportNote(note.id) }
            Divider()
            Button("Delete", role: .destructive) { app.deleteNote(note.id) }
        }
    }

    /// Tags in use — click one to show only its notes.
    private var tagStrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                Image(systemName: "tag")
                    .font(.muse(11, weight: .medium))
                    .foregroundStyle(theme.textMuted)
                ForEach(vm.allTags, id: \.self) { tag in
                    ChipButton(title: "#\(tag)", isSelected: vm.tagFilter == tag, theme: theme, height: 24) {
                        withAnimation(Motion.select) { vm.toggleTagFilter(tag) }
                    }
                }
                if vm.tagFilter != nil {
                    Button("Clear") { withAnimation(Motion.select) { vm.tagFilter = nil } }
                        .buttonStyle(.plain)
                        .font(.muse(11.5, weight: .medium))
                        .foregroundStyle(theme.accent)
                }
            }
            .padding(.vertical, 1)
        }
        .scrollIndicators(.never)
    }

    // MARK: Editor

    private var editor: some View {
        VStack(spacing: 0) {
            if let note = vm.selected {
                NoteEditorView(note: note, theme: theme)
            } else {
                EmptyHero(
                    title: app.store.notes.isEmpty ? "No notes yet" : "No note selected",
                    message: app.store.notes.isEmpty
                        ? "Write anything — or save a reply from a chat, or a board's summary, as a note."
                        : "Pick one on the left, or start a new note.",
                    theme: theme,
                    primary: .init(title: "New note", systemImage: Icon.plus) { app.newNote() }
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Editor

/// One note, edited like Apple Notes: the first line is the title, and the
/// whole note is a rich document.
struct NoteEditorView: View {
    @Environment(AppModel.self) private var app
    var note: Note
    var theme: MuseTheme

    @State private var editor = RichTextController()
    @State private var linkDraft: LinkDraft?

    private var vm: NotesViewModel { app.notes }

    var body: some View {
        VStack(spacing: 0) {
            header
            toolbar
            meta
                .padding(.horizontal, 48)
                .padding(.top, 14)
            RichNoteEditor(
                noteID: note.id,
                load: { RichText.document(for: note) },
                controller: editor,
                accent: NSColor(theme.accent),
                onChange: { id, text in vm.saveRichText(text, for: id) }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            AskField(
                text: Binding(get: { vm.askField }, set: { vm.askField = $0 }),
                placeholder: "Ask about this note, or ask for a tighter version…",
                theme: theme,
                leadingChip: nil
            ) {
                let question = vm.askField
                guard !question.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                guard app.allowChatQuery() else { return }
                vm.askField = ""
                app.startChat(with: "About the note “\(note.title)”:\n\n\(note.body)\n\n\(question)", projectID: note.projectID, alreadyAllowed: true)
            }
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 18)
        }
        .onAppear(perform: configureEditor)
        .sheet(item: $linkDraft) { draft in
            LinkSheet(
                draft: draft,
                theme: theme,
                onApply: { text, url in
                    linkDraft = nil
                    editor.applyLink(text: text, url: url)
                },
                onRemove: {
                    linkDraft = nil
                    editor.removeLink()
                },
                onCancel: {
                    linkDraft = nil
                    editor.cancelLink()
                }
            )
        }
    }

    private func configureEditor() {
        editor.onRequestLink = { [self] draft in
            linkDraft = draft
        }
    }

    // MARK: Header

    private var header: some View {
        ScreenHeader(theme: theme) {
            HStack(spacing: 10) {
                Breadcrumb(trail: ["Notes", note.title], theme: theme)
                HStack(spacing: 5) {
                    LiveDot(color: theme.accent, size: 5)
                    Text(vm.savedLabel)
                        .font(.muse(11))
                        .foregroundStyle(theme.isDark ? Color(hex: "C8DEFF") : theme.accent)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule(style: .continuous).fill(theme.accentWash))
            }
        } trailing: {
            HStack(spacing: 10) {
                ShareMenu(
                    theme: theme,
                    title: note.title,
                    markdown: MarkdownExport.note(note),
                    height: 30,
                    onCopy: { app.copyNote(note.id) },
                    onExport: { app.exportNote(note.id) }
                )
                MoreMenu(theme: theme, size: 30) {
                    Button("Find…") { editor.showFind() }
                    Divider()
                    Button("Duplicate") { app.duplicateNote(note.id) }
                    Button("Add Tag…") { app.addTag(to: note.id) }
                    MoveToProjectMenu(currentProjectID: note.projectID) { app.moveNote(note.id, to: $0) }
                    Divider()
                    Button("Export as Markdown…") { app.exportNote(note.id) }
                    Divider()
                    Button("Delete Note", role: .destructive) { app.deleteNote(note.id) }
                }
            }
        }
    }

    // MARK: Toolbar (Apple Notes style)

    private var toolbar: some View {
        HStack(spacing: 4) {
            formatMenu
            divider
            toggle(Icon.bold, "Bold (⌘B)", editor.isBold) { editor.toggleBold() }
            toggle(Icon.italic, "Italic (⌘I)", editor.isItalic) { editor.toggleItalic() }
            toggle("underline", "Underline (⌘U)", editor.isUnderline) { editor.toggleUnderline() }
            toggle("strikethrough", "Strikethrough (⇧⌘X)", editor.isStrikethrough) { editor.toggleStrikethrough() }
            divider
            toggle(Icon.checklist, "Checklist (⇧⌘L)", editor.list == .check) { editor.toggleList(.check) }
            listMenu
            toggle("decrease.indent", "Outdent (⌘[)", false) { editor.indent(-1) }
            toggle("increase.indent", "Indent (⌘])", false) { editor.indent(1) }
            divider
            colorMenu
            toggle(Icon.link, "Add link (⌘K)", false) { editor.requestLink() }
            toggle(Icon.attach, "Add an image or file", false) { attachFiles() }
            Spacer(minLength: 0)
            toggle(Icon.search, "Find (⌘F)", false) { editor.showFind() }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 8)
        .hairline(theme, edge: .bottom)
    }

    private var divider: some View {
        Rectangle().fill(theme.hairline).frame(width: 1, height: 18).padding(.horizontal, 4)
    }

    private func toggle(_ systemImage: String, _ label: String, _ isActive: Bool, action: @escaping () -> Void) -> some View {
        PlainIconButton(systemImage: systemImage, label: label, theme: theme, size: 30, isActive: isActive, action: action)
    }

    /// "Aa" — paragraph styles, like the Notes format button.
    private var formatMenu: some View {
        Menu {
            ForEach(BlockStyle.allCases) { style in
                Button {
                    editor.setBlock(style)
                } label: {
                    if editor.block == style && editor.list == nil {
                        Label("\(style.label)    \(style.shortcut)", systemImage: "checkmark")
                    } else {
                        Text("\(style.label)    \(style.shortcut)")
                    }
                }
            }
            Divider()
            ForEach(ListKind.allCases) { kind in
                Button {
                    editor.toggleList(kind)
                } label: {
                    if editor.list == kind {
                        Label("\(kind.label)    \(kind.shortcut)", systemImage: "checkmark")
                    } else {
                        Text("\(kind.label)    \(kind.shortcut)")
                    }
                }
            }
        } label: {
            MenuChrome(theme: theme, height: 30) {
                HStack(spacing: 6) {
                    Text("Aa").font(.muse(13, weight: .semibold))
                    Text(editor.list?.label ?? editor.block.label)
                        .font(.muse(12))
                        .foregroundStyle(theme.textSecondary)
                    Image(systemName: Icon.chevronDown)
                        .font(.muse(9, weight: .semibold))
                        .foregroundStyle(theme.textMuted)
                }
                .padding(.horizontal, 10)
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Text style")
    }

    private var listMenu: some View {
        Menu {
            ForEach([ListKind.bullet, .dash, .number]) { kind in
                Button {
                    editor.toggleList(kind)
                } label: {
                    if editor.list == kind {
                        Label("\(kind.label)    \(kind.shortcut)", systemImage: "checkmark")
                    } else {
                        Text("\(kind.label)    \(kind.shortcut)")
                    }
                }
            }
        } label: {
            Image(systemName: editor.list.map { $0 == .check ? "list.bullet" : $0.systemImage } ?? "list.bullet")
                .font(.muse(13, weight: .medium))
                .foregroundStyle([.bullet, .dash, .number].contains(editor.list) ? theme.accent : theme.textSecondary)
                .frame(width: 30, height: 30)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Lists")
    }

    private var colorMenu: some View {
        Menu {
            Section("Text Colour") {
                Button("Default") { editor.setColor(nil) }
                ForEach(Self.palette, id: \.name) { item in
                    Button(item.name) { editor.setColor(item.color) }
                }
            }
            Section("Highlight") {
                ForEach(Self.palette, id: \.name) { item in
                    Button(item.name) { editor.setHighlight(item.color.withAlphaComponent(0.28)) }
                }
                Button("Remove Highlight") { editor.setHighlight(nil) }
            }
        } label: {
            Image(systemName: "paintpalette")
                .font(.muse(13, weight: .medium))
                .foregroundStyle(theme.textSecondary)
                .frame(width: 30, height: 30)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Text colour and highlight")
    }

    private static let palette: [(name: String, color: NSColor)] = [
        ("Red", .systemRed), ("Orange", .systemOrange), ("Yellow", .systemYellow),
        ("Green", .systemGreen), ("Blue", .systemBlue), ("Purple", .systemPurple), ("Pink", .systemPink)
    ]

    private func attachFiles() {
        let urls = FileService.pickFiles(title: "Add to note")
        guard !urls.isEmpty else { return }
        editor.insertFiles(urls)
    }

    // MARK: Meta

    private var meta: some View {
        HStack(spacing: 8) {
            if let source = note.sourceTitle {
                HStack(spacing: 6) {
                    Image(systemName: note.origin.systemImage).font(.muse(10, weight: .medium))
                    Text("From \(source)").font(.muse(11.5, weight: .medium))
                }
                .foregroundStyle(theme.isDark ? Color(hex: "C8DEFF") : theme.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule(style: .continuous).fill(theme.accentWash))
                .overlay(Capsule(style: .continuous).strokeBorder(theme.accentEdge, lineWidth: 1))
            }
            ForEach(note.tags, id: \.self) { tag in
                HStack(spacing: 5) {
                    Button {
                        withAnimation(Motion.select) { vm.toggleTagFilter(tag) }
                    } label: {
                        Text("#\(tag)")
                            .font(.muse(11.5))
                            .foregroundStyle(theme.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .help("Show notes tagged #\(tag)")
                    Button {
                        withAnimation(Motion.select) { vm.removeTag(tag, from: note.id) }
                    } label: {
                        Image(systemName: Icon.close)
                            .font(.muse(8, weight: .bold))
                            .foregroundStyle(theme.textMuted)
                            .frame(width: 14, height: 14)
                            .background(Circle().fill(theme.cardFillHover))
                    }
                    .buttonStyle(.plain)
                    .help("Remove tag")
                    .accessibilityLabel("Remove tag \(tag)")
                }
                .padding(.leading, 10)
                .padding(.trailing, 5)
                .padding(.vertical, 3)
                .background(Capsule(style: .continuous).fill(theme.cardFill))
                .overlay(Capsule(style: .continuous).strokeBorder(theme.cardStroke, lineWidth: 1))
                .contextMenu {
                    Button("Show Notes Tagged #\(tag)") { vm.tagFilter = tag }
                    Button("Remove Tag", role: .destructive) { vm.removeTag(tag, from: note.id) }
                }
            }
            Button {
                app.addTag(to: note.id)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: Icon.plus).font(.muse(9, weight: .bold))
                    Text("Tag").font(.muse(11.5))
                }
                .foregroundStyle(theme.textMuted)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .overlay(Capsule(style: .continuous).strokeBorder(theme.cardStroke, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
            }
            .buttonStyle(.plain)
            .help("Add a tag")
            Spacer(minLength: 0)
            Text(note.updatedAt.formatted(date: .abbreviated, time: .shortened))
                .font(.muse(11.5))
                .foregroundStyle(theme.textMuted)
        }
    }
}

// MARK: - Link sheet

/// Add or edit a link, like Notes: the text to show and the address.
struct LinkSheet: View {
    var draft: LinkDraft
    var theme: MuseTheme
    var onApply: (_ text: String, _ url: URL) -> Void
    var onRemove: () -> Void
    var onCancel: () -> Void

    @State private var text = ""
    @State private var address = ""
    @FocusState private var focus: Field?

    private enum Field { case text, address }

    /// "example.com" → https://example.com; emails → mailto:.
    static func url(from value: String) -> URL? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(" ") else { return nil }
        if trimmed.contains("://") || trimmed.hasPrefix("mailto:") || trimmed.hasPrefix("tel:") {
            return URL(string: trimmed)
        }
        if trimmed.contains("@"), !trimmed.contains("/") {
            return URL(string: "mailto:" + trimmed)
        }
        guard trimmed.contains(".") else { return nil }
        return URL(string: "https://" + trimmed)
    }

    private var url: URL? { Self.url(from: address) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: Icon.link)
                    .font(.muse(14, weight: .medium))
                    .foregroundStyle(theme.accent)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.accentWash))
                Text(draft.isEditing ? "Edit Link" : "Add Link")
                    .font(.muse(16, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
            }

            field("Text", placeholder: "Text to show", text: $text, field: .text)
            field("Link", placeholder: "https://example.com", text: $address, field: .address)

            if !address.isEmpty && url == nil {
                Text("Enter a web address like example.com or an email address.")
                    .font(.muse(11.5))
                    .foregroundStyle(Color(hex: "F0796B"))
            }

            HStack(spacing: 10) {
                if draft.isEditing {
                    Button("Remove Link", role: .destructive, action: onRemove)
                }
                Spacer(minLength: 0)
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button(draft.isEditing ? "Save" : "Add Link", action: apply)
                    .keyboardShortcut(.defaultAction)
                    .disabled(url == nil)
            }
            .controlSize(.large)
        }
        .padding(22)
        .frame(width: 420)
        .onAppear {
            text = draft.text
            address = draft.url
            if draft.url.isEmpty, let detected = Self.url(from: draft.text), draft.text.contains(".") {
                // Selected text that is itself an address: prefill it.
                address = detected.absoluteString
            }
            focus = address.isEmpty ? .address : .text
        }
    }

    private func field(_ label: String, placeholder: String, text: Binding<String>, field: Field) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.muse(12, weight: .medium))
                .foregroundStyle(theme.textSecondary)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.muse(14))
                .foregroundStyle(theme.textPrimary)
                .focused($focus, equals: field)
                .onSubmit(apply)
                .padding(.horizontal, 12)
                .frame(height: 38)
                .glassField(theme, radius: Metric.controlRadius, focused: focus == field)
        }
    }

    private func apply() {
        guard let url else { return }
        onApply(text.trimmingCharacters(in: .whitespacesAndNewlines), url)
    }
}
