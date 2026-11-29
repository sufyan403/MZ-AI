//
//  AppModel+Actions.swift
//  MZ-AI-Workspace
//
//  The actions behind menus, header buttons and sheets that span more than
//  one screen: attachments and dictation, rename / move / duplicate / export,
//  project knowledge, the activity feed, and plans.
//

import SwiftUI
import StoreKit
import UniformTypeIdentifiers

/// Which composer an attachment goes into.
enum ComposerTarget {
    case home, chat
}

/// One row in the bell's activity list.
struct ActivityItem: Identifiable {
    enum Target {
        case chat(UUID), board(UUID), note(UUID), project(UUID)
    }

    var id: UUID
    var title: String
    var detail: String
    var systemImage: String
    var date: Date
    var target: Target
}

extension AppModel {

    // MARK: - Attachments & dictation

    /// Shows an open panel and copies the chosen files into the container.
    func pickAttachments(imagesOnly: Bool = false) -> [Attachment] {
        let urls = FileService.pickFiles(
            title: imagesOnly ? "Add an image" : "Attach files",
            types: imagesOnly ? [.image] : nil
        )
        return importAttachments(urls)
    }

    func importAttachments(_ urls: [URL]) -> [Attachment] {
        let files = urls.compactMap(FileService.importAttachment(from:))
        if files.count < urls.count {
            show(toast: "Some files couldn't be attached", systemImage: Icon.attach)
        }
        return files
    }

    func attach(imagesOnly: Bool = false, to target: ComposerTarget) {
        add(pickAttachments(imagesOnly: imagesOnly), to: target)
    }

    func add(_ files: [Attachment], to target: ComposerTarget) {
        guard !files.isEmpty else { return }
        switch target {
        case .home: home.attachments.append(contentsOf: files)
        case .chat: chat.attach(files)
        }
    }

    func removeAttachment(_ attachment: Attachment, from target: ComposerTarget) {
        switch target {
        case .home: home.removeAttachment(attachment)
        case .chat: chat.removeAttachment(attachment)
        }
    }

    func dictate() {
        if !Dictation.start() {
            show(toast: "Click into a text field first, then dictate", systemImage: Icon.dictate)
        }
    }

    /// Home › Quick actions › Summarise a document.
    func summariseDocument() {
        let files = FileService.pickFiles(
            title: "Choose a document to summarise",
            types: [.plainText, .pdf, .text, .sourceCode, .json, .markdown],
            allowsMultiple: false
        )
        let attached = importAttachments(files)
        guard !attached.isEmpty else { return }
        withFileConsent(for: attached) { [weak self] in
            self?.startChat(with: "Summarise this document.", attachments: attached)
        }
    }

    // MARK: - Prompts

    func ask(
        _ title: String,
        message: String = "",
        placeholder: String = "",
        text: String = "",
        confirm: String = "Save",
        onSubmit: @escaping (String) -> Void
    ) {
        prompt = TextPrompt(
            title: title,
            message: message,
            placeholder: placeholder,
            text: text,
            confirmTitle: confirm,
            onSubmit: onSubmit
        )
    }

    // MARK: - Chats

    func renameChat(_ id: UUID) {
        guard let current = store.chat(id) else { return }
        ask("Rename chat", placeholder: "Chat title", text: current.title) { [weak self] title in
            guard let self, var chat = self.store.chat(id) else { return }
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            chat.title = trimmed
            self.store.update(chat)
        }
    }

    func deleteChat(_ id: UUID) {
        let wasOpen = route == .chat(id)
        if chat.chatID == id { chat.select(nil) }
        store.deleteChat(id)
        if wasOpen { replaceRoute(with: .home) }
        show(toast: "Chat deleted", systemImage: Icon.trash)
    }

    func moveChat(_ id: UUID, to projectID: UUID?) {
        guard requirePro() else { return }
        store.move(chat: id, to: projectID)
        show(toast: moveMessage(projectID), systemImage: Icon.projects)
    }

    func exportChat(_ id: UUID) {
        guard requirePro() else { return }
        guard let chat = store.chat(id) else { return }
        if FileService.export(MarkdownExport.chat(chat), suggestedName: chat.title) != nil {
            show(toast: "Chat exported", systemImage: Icon.share)
            askForRating()
        }
    }

    func copyChat(_ id: UUID) {
        guard requirePro() else { return }
        guard let chat = store.chat(id) else { return }
        Pasteboard.copy(MarkdownExport.chat(chat))
        show(toast: "Thread copied as Markdown", systemImage: Icon.copy)
        askForRating()
    }

    /// Chat › right rail › a file artifact: open the project's files.
    func openFiles(for projectID: UUID?) {
        guard requirePro() else { return }
        guard let projectID, store.project(projectID) != nil else {
            show(toast: "This chat isn't in a project — files live in projects", systemImage: Icon.file)
            return
        }
        open(project: projectID)
        projects.tab = .files
    }

    // MARK: - Notes

    func duplicateNote(_ id: UUID) {
        guard allowCreate(.note) else { return }
        guard let copy = store.duplicate(note: id) else { return }
        openNotes(select: copy.id)
        show(toast: "Duplicated as “\(copy.title)”", systemImage: Icon.copy)
    }

    func deleteNote(_ id: UUID) {
        guard let note = store.note(id) else { return }
        notes.delete(note)
        show(toast: "Note deleted", systemImage: Icon.trash)
    }

    func moveNote(_ id: UUID, to projectID: UUID?) {
        guard requirePro() else { return }
        store.move(note: id, to: projectID)
        show(toast: moveMessage(projectID), systemImage: Icon.projects)
    }

    func exportNote(_ id: UUID) {
        guard requirePro() else { return }
        guard let note = store.note(id) else { return }
        if FileService.export(MarkdownExport.note(note), suggestedName: note.title) != nil {
            show(toast: "Note exported", systemImage: Icon.share)
            askForRating()
        }
    }

    func copyNote(_ id: UUID) {
        guard requirePro() else { return }
        guard let note = store.note(id) else { return }
        Pasteboard.copy(MarkdownExport.note(note))
        show(toast: "Note copied as Markdown", systemImage: Icon.copy)
        askForRating()
    }

    func addTag(to id: UUID) {
        ask("Add tags", message: "Separate several with commas.", placeholder: "e.g. billing, q4", confirm: "Add") { [weak self] value in
            guard let self, var note = self.store.note(id) else { return }
            let tags = value
                .split(whereSeparator: { $0 == "," || $0 == " " })
                .map { $0.replacingOccurrences(of: "#", with: "").trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let added = tags.filter { !note.tags.contains($0) }
            guard !added.isEmpty else { return }
            note.tags.append(contentsOf: added)
            self.notes.update(note)
        }
    }

    func setDecision(on id: UUID) {
        guard let current = store.note(id) else { return }
        ask(
            current.decision == nil ? "Add a decision" : "Edit the decision",
            message: "Shown as the callout under the note body.",
            placeholder: "What was decided",
            text: current.decision ?? ""
        ) { [weak self] text in
            guard let self, var note = self.store.note(id) else { return }
            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            note.decision = clean.isEmpty ? nil : clean
            self.notes.update(note)
        }
    }

    // MARK: - Boards

    func renameBoard(_ id: UUID) {
        guard let current = store.board(id) else { return }
        ask("Rename board", placeholder: "Board title", text: current.title) { [weak self] title in
            guard let self, var board = self.store.board(id) else { return }
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            board.title = trimmed
            self.store.update(board)
        }
    }

    func duplicateBoard(_ id: UUID) {
        guard allowCreate(.board) else { return }
        guard let copy = store.duplicate(board: id) else { return }
        open(board: copy.id)
        show(toast: "Duplicated as “\(copy.title)”", systemImage: Icon.copy)
    }

    func deleteBoard(_ id: UUID) {
        let wasOpen = route == .board(id)
        store.deleteBoard(id)
        if wasOpen {
            if let next = store.recentBoards.first {
                board.select(next.id)
                replaceRoute(with: .board(next.id))
            } else {
                board.select(nil)
                replaceRoute(with: .home)
            }
        }
        show(toast: "Board deleted", systemImage: Icon.trash)
    }

    func moveBoard(_ id: UUID, to projectID: UUID?) {
        guard requirePro() else { return }
        store.move(board: id, to: projectID)
        show(toast: moveMessage(projectID), systemImage: Icon.projects)
    }

    func exportBoard(_ id: UUID) {
        guard requirePro() else { return }
        guard let board = store.board(id) else { return }
        if FileService.export(MarkdownExport.board(board), suggestedName: board.title) != nil {
            show(toast: "Board exported", systemImage: Icon.share)
            askForRating()
        }
    }

    func copyBoard(_ id: UUID) {
        guard requirePro() else { return }
        guard let board = store.board(id) else { return }
        Pasteboard.copy(MarkdownExport.board(board))
        show(toast: "Board copied as Markdown", systemImage: Icon.copy)
        askForRating()
    }

    // MARK: - Projects

    func editProject(_ id: UUID) {
        guard requirePro() else { return }
        guard let project = store.project(id) else { return }
        projects.beginEdit(project)
        isNewProjectPresented = true
    }

    func toggleArchive(_ id: UUID) {
        guard requirePro() else { return }
        guard let project = store.project(id) else { return }
        store.setArchived(!project.isArchived, project: id)
        show(
            toast: project.isArchived ? "“\(project.name)” restored" : "“\(project.name)” archived",
            systemImage: Icon.projects
        )
    }

    func deleteProject(_ id: UUID) {
        guard requirePro() else { return }
        guard let project = store.project(id) else { return }
        let wasOpen = route == .project(id)
        projects.delete(project)
        try? FileManager.default.removeItem(at: FileService.knowledgeFolder(for: id))
        if wasOpen { replaceRoute(with: .projects) }
        show(toast: "“\(project.name)” deleted", systemImage: Icon.trash)
    }

    func addKnowledge(to id: UUID) {
        guard requirePro() else { return }
        let urls = FileService.pickFiles(title: "Add files as project knowledge")
        guard !urls.isEmpty, var project = store.project(id) else { return }
        let names = FileService.importKnowledge(urls, into: id)
        guard !names.isEmpty else {
            show(toast: "Those files couldn't be added", systemImage: Icon.file)
            return
        }
        project.knowledgeFiles.append(contentsOf: names)
        store.update(project)
        show(toast: names.count == 1 ? "Added \(names[0])" : "Added \(names.count) files", systemImage: Icon.file)
    }

    func openKnowledge(_ name: String, in id: UUID) {
        if !FileService.open(FileService.knowledgeURL(name, in: id)) {
            show(toast: "“\(name)” is listed but its file isn't stored here", systemImage: Icon.file)
        }
    }

    func revealKnowledge(_ name: String, in id: UUID) {
        guard let url = FileService.knowledgeURL(name, in: id) else {
            show(toast: "“\(name)” is listed but its file isn't stored here", systemImage: Icon.file)
            return
        }
        FileService.reveal(url)
    }

    func removeKnowledge(_ name: String, from id: UUID) {
        guard var project = store.project(id) else { return }
        project.knowledgeFiles.removeAll { $0 == name }
        store.update(project)
        FileService.removeKnowledge(name, in: id)
        show(toast: "Removed \(name)", systemImage: Icon.trash)
    }

    private func moveMessage(_ projectID: UUID?) -> String {
        if let project = store.project(projectID) { return "Moved to “\(project.name)”" }
        return "Removed from its project"
    }

    // MARK: - Activity (the bell)

    var activity: [ActivityItem] {
        var items: [ActivityItem] = []
        for chat in store.chats where !chat.messages.isEmpty {
            items.append(ActivityItem(id: chat.id, title: chat.title, detail: "Chat · \(chat.messages.count) messages", systemImage: Icon.chat, date: chat.updatedAt, target: .chat(chat.id)))
        }
        for board in store.boards {
            let detail = "Board · \(board.stickyCount) stickies"
            items.append(ActivityItem(id: board.id, title: board.title, detail: detail, systemImage: Icon.board, date: board.updatedAt, target: .board(board.id)))
        }
        for note in store.notes {
            items.append(ActivityItem(id: note.id, title: note.title, detail: "Note · \(note.originLabel)", systemImage: Icon.notes, date: note.updatedAt, target: .note(note.id)))
        }
        for project in store.projects where !project.isArchived {
            items.append(ActivityItem(id: project.id, title: project.name, detail: "Project updated", systemImage: Icon.projects, date: project.updatedAt, target: .project(project.id)))
        }
        return Array(items.sorted { $0.date > $1.date }.prefix(10))
    }

    var unreadActivityCount: Int {
        activity.filter { $0.date > activitySeenAt }.count
    }

    func markActivitySeen() {
        activitySeenAt = .now
    }

    func open(_ item: ActivityItem) {
        switch item.target {
        case .chat(let id): open(chat: id)
        case .board(let id): open(board: id)
        case .note(let id): openNotes(select: id)
        case .project(let id): open(project: id)
        }
    }

    // MARK: - Home widgets

    func setWidget(_ widget: HomeWidget, hidden: Bool) {
        withAnimation(Motion.select) {
            if hidden { hiddenWidgets.insert(widget) } else { hiddenWidgets.remove(widget) }
        }
    }

    func isVisible(_ widget: HomeWidget) -> Bool { !hiddenWidgets.contains(widget) }

    // MARK: - Plans

    /// Opens the premium screen as a sheet (swapping out Settings if it's up).
    func presentUpgrade() {
        present(.upgrade)
    }

    func dismissSheet() {
        sheet = nil
    }

    /// A sheet can't replace another in place: close the current one, then
    /// open the next once it has gone.
    private func present(_ next: AppSheet) {
        guard sheet != nil, sheet != next else {
            sheet = next
            return
        }
        sheet = nil
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            self?.sheet = next
        }
    }

    // MARK: - Account

    var initials: String {
        let parts = displayName.split(separator: " ").compactMap(\.first).prefix(2)
        let value = parts.map(String.init).joined().uppercased()
        return value.isEmpty ? "ME" : value
    }

    func openSettings() {
        present(.settings)
    }

    // MARK: - Settings rows

    func restorePurchases() {
        Task {
            do {
                if try await purchases.restore() {
                    show(toast: "Muse Pro restored", systemImage: "checkmark.seal.fill")
                } else {
                    show(toast: "No active Muse Pro subscription found", systemImage: Icon.retry)
                }
            } catch {
                show(toast: "Restore failed: \(error.localizedDescription)", systemImage: Icon.retry)
            }
        }
    }

    func rateApp() {
        if !AppLinks.appStoreID.isEmpty,
           let url = URL(string: "macappstore://apps.apple.com/app/id\(AppLinks.appStoreID)?action=write-review") {
            NSWorkspace.shared.open(url)
        } else {
            askForRating(force: true)
        }
    }

    /// Asks macOS for its native App Store rating prompt — after a new chat,
    /// note or project, a save or share, and a finished reply. macOS decides
    /// whether it actually appears: at most three times a year for App Store
    /// builds (always while running from Xcode). Never over a sheet, and not
    /// twice within a minute.
    func askForRating(force: Bool = false) {
        if !force, let last = lastRatingRequest, Date.now.timeIntervalSince(last) < 60 { return }
        lastRatingRequest = .now
        Task { @MainActor [weak self] in
            // Let the screen settle (navigation, toasts) first.
            try? await Task.sleep(for: .seconds(1.2))
            guard let self, self.sheet == nil, !self.isNewProjectPresented else { return }
            guard let controller = NSApp.keyWindow?.contentViewController ?? NSApp.mainWindow?.contentViewController else { return }
            AppStore.requestReview(in: controller)
        }
    }

    func contactSupport() {
        if let url = AppLinks.contactUs, NSWorkspace.shared.open(url) { return }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = AppLinks.supportEmail
        components.queryItems = [
            URLQueryItem(name: "subject", value: "Muse support"),
            URLQueryItem(name: "body", value: "\n\n—\nMuse \(version) (\(build)) · macOS \(os)")
        ]
        if let url = components.url, NSWorkspace.shared.open(url) { return }
        show(toast: "No email app is set up on this Mac", systemImage: "envelope")
    }

    func openPrivacyPolicy() {
        guard let url = AppLinks.privacyPolicy else {
            show(toast: "Add the Privacy Policy link in AppLinks.swift", systemImage: "hand.raised")
            return
        }
        NSWorkspace.shared.open(url)
    }

    func openTermsOfService() {
        guard let url = AppLinks.termsOfService else {
            show(toast: "Add the Terms of Service link in AppLinks.swift", systemImage: Icon.file)
            return
        }
        NSWorkspace.shared.open(url)
    }

    /// Deletes every chat. Notes, boards and projects stay.
    func clearChatHistory() {
        let count = store.chats.count
        chat.select(nil)
        store.chats.removeAll()
        store.didChange?()
        if isChatRoute { replaceRoute(with: .home) }
        show(toast: count == 1 ? "1 chat deleted" : "\(count) chats deleted", systemImage: Icon.trash)
    }
}
