//
//  AppModel.swift
//  MZ-AI-Workspace
//
//  The composition root: it owns the services, the store and one view model
//  per screen, and it is the only thing that knows which screen is showing.
//

import SwiftUI
import Observation
import os

enum Route: Hashable {
    case home
    case chat(UUID)
    case board(UUID)
    case notes
    case projects
    case project(UUID)
}

struct Toast: Identifiable, Equatable {
    var id = UUID()
    var message: String
    var systemImage: String = "checkmark.circle"
}

/// The modal cards drawn over the window (same scrim as New project).
enum AppSheet: Identifiable, Equatable {
    case upgrade
    case settings

    var id: String {
        switch self {
        case .upgrade: "upgrade"
        case .settings: "settings"
        }
    }
}

/// A one-field prompt — rename, add a tag, edit a task — shown as an alert.
struct TextPrompt: Identifiable {
    var id = UUID()
    var title: String
    var message: String = ""
    var placeholder: String = ""
    var text: String = ""
    var confirmTitle: String = "Save"
    var onSubmit: (String) -> Void
}

/// The widgets on Home, which Edit widgets can hide and restore.
enum HomeWidget: String, CaseIterable, Identifiable, Codable {
    case workspace, quickActions, notes, recentBoards, whatsNew

    var id: String { rawValue }

    var title: String {
        switch self {
        case .workspace: "Workspace"
        case .quickActions: "Quick actions"
        case .notes: "Notes"
        case .recentBoards: "Recent boards"
        case .whatsNew: "What's new"
        }
    }
}

@MainActor
@Observable
final class AppModel {

    // MARK: Services

    let store: WorkspaceStore
    let network = NetworkMonitor()
    let purchases = PurchaseManager()
    let assistant: AssistantService = FirebaseAssistantService()
    private let persistence: PersistenceService
    private let log = Logger(subsystem: "co.mz.ai.workspace", category: "app")

    // MARK: Screen view models

    let home: HomeViewModel
    let chat: ChatViewModel
    let notes: NotesViewModel
    let board: BoardViewModel
    let projects: ProjectsViewModel

    // MARK: Navigation

    private(set) var route: Route = .home
    private var backStack: [Route] = []
    var isSidebarCollapsed = false
    var isSearchPresented = false
    var isNewProjectPresented = false
    var toast: Toast?
    var sheet: AppSheet?
    var prompt: TextPrompt?
    /// A send with files waiting for the AI file consent alert.
    var pendingFileSend: (() -> Void)?
    var isEditingWidgets = false

    // MARK: Settings

    var accent: MuseAccent {
        didSet { defaults.set(accent.rawValue, forKey: Keys.accent) }
    }

    var desktop: MuseDesktop {
        didSet { defaults.set(desktop.rawValue, forKey: Keys.desktop) }
    }

    var appearance: MuseAppearance {
        didSet {
            defaults.set(appearance.rawValue, forKey: Keys.appearance)
            Self.applyAppearance(appearance)
        }
    }

    /// Sets the window appearance directly: SwiftUI's preferredColorScheme
    /// doesn't switch back when going from Dark to Match System.
    static func applyAppearance(_ appearance: MuseAppearance) {
        switch appearance {
        case .system: NSApp?.appearance = nil
        case .light: NSApp?.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp?.appearance = NSAppearance(named: .darkAqua)
        }
    }

    var displayName: String {
        didSet { defaults.set(displayName, forKey: Keys.displayName) }
    }

    var model: AssistantModel {
        didSet {
            defaults.set(model.rawValue, forKey: Keys.model)
            chat.model = model
        let initialAppearance = appearance
        DispatchQueue.main.async { Self.applyAppearance(initialAppearance) }
        }
    }

    var hiddenWidgets: Set<HomeWidget> {
        didSet { defaults.set(hiddenWidgets.map(\.rawValue), forKey: Keys.hiddenWidgets) }
    }

    /// Activity newer than this shows as unread on the bell.
    var activitySeenAt: Date {
        didSet { defaults.set(activitySeenAt, forKey: Keys.activitySeenAt) }
    }

    private let defaults = UserDefaults.standard
    /// When the rating prompt was last asked for — so two triggers in a row
    /// (say, save then a new note) don't fire it twice.
    @ObservationIgnored var lastRatingRequest: Date?
    private var saveTask: Task<Void, Never>?

    private enum Keys {
        static let accent = "settings.accent"
        static let desktop = "settings.desktop"
        static let appearance = "settings.appearance"
        static let displayName = "settings.displayName"
        static let model = "settings.model"
        static let hiddenWidgets = "settings.hiddenWidgets"
        static let activitySeenAt = "settings.activitySeenAt"
        static let restoredSampleContent = "migration.restoredSampleContent"
        static let removedSampleChats = "migration.removedSampleChats"
        static let removedSampleNotes = "migration.removedSampleNotes"
        static let freeChatQueriesUsed = "free.chatQueriesUsed"
        static let freeBoardsCreated = "free.boardsCreated"
        static let freeNotesCreated = "free.notesCreated"
        static let aiFileConsent = "privacy.aiFileConsent"
    }

    // MARK: Init

    init() {
        let persistence = PersistenceService()
        self.persistence = persistence
        let restored = persistence.load()
        let store = WorkspaceStore(snapshot: restored ?? SampleData.snapshot())
        let assistant = FirebaseAssistantService()

        self.store = store
        self.home = HomeViewModel(store: store)
        self.chat = ChatViewModel(store: store, assistant: assistant)
        self.notes = NotesViewModel(store: store)
        self.board = BoardViewModel(store: store)
        self.projects = ProjectsViewModel(store: store)

        accent = MuseAccent(rawValue: defaults.string(forKey: Keys.accent) ?? "") ?? .blue
        desktop = MuseDesktop(rawValue: defaults.string(forKey: Keys.desktop) ?? "") ?? .black
        appearance = MuseAppearance(rawValue: defaults.string(forKey: Keys.appearance) ?? "") ?? .dark
        displayName = defaults.string(forKey: Keys.displayName) ?? "Your workspace"
        model = AssistantModel(rawValue: defaults.string(forKey: Keys.model) ?? "") ?? .pro
        hiddenWidgets = Set((defaults.stringArray(forKey: Keys.hiddenWidgets) ?? []).compactMap(HomeWidget.init(rawValue:)))
        activitySeenAt = defaults.object(forKey: Keys.activitySeenAt) as? Date ?? .distantPast
        chat.model = model
        let initialAppearance = appearance
        DispatchQueue.main.async { Self.applyAppearance(initialAppearance) }

        if restored != nil, !defaults.bool(forKey: Keys.restoredSampleContent) {
            Self.restoreSampleContent(into: store)
            defaults.set(true, forKey: Keys.restoredSampleContent)
        if !defaults.bool(forKey: Keys.removedSampleNotes) {
            Self.removeExtraSampleNotes(from: store)
            defaults.set(true, forKey: Keys.removedSampleNotes)
            persistence.save(store.snapshot)
        }
        if !defaults.bool(forKey: Keys.removedSampleChats) {
            Self.removeSampleChats(from: store)
            defaults.set(true, forKey: Keys.removedSampleChats)
            persistence.save(store.snapshot)
        }
            persistence.save(store.snapshot)
        }
        defaults.set(true, forKey: Keys.restoredSampleContent)
        if !defaults.bool(forKey: Keys.removedSampleNotes) {
            Self.removeExtraSampleNotes(from: store)
            defaults.set(true, forKey: Keys.removedSampleNotes)
            persistence.save(store.snapshot)
        }
        if !defaults.bool(forKey: Keys.removedSampleChats) {
            Self.removeSampleChats(from: store)
            defaults.set(true, forKey: Keys.removedSampleChats)
            persistence.save(store.snapshot)
        }

        board.select(store.recentBoards.first?.id)
        notes.select(store.recentNotes.first?.id)
        projects.select(store.pinnedProject?.id)

        store.didChange = { [weak self] in self?.scheduleSave() }
        chat.allowSend = { [weak self] in self?.allowChatQuery() ?? false }
        chat.onReplyFinished = { [weak self] in self?.askForRating() }

        if restored == nil {
            log.info("Seeded a fresh workspace at \(persistence.storeLocation, privacy: .public)")
        }
    }

    // MARK: Theme

    func theme(for scheme: ColorScheme) -> MuseTheme {
        .make(scheme, accent: accent, desktop: desktop)
    }

    var isOffline: Bool { network.status == .offline }

    // MARK: Navigation

    func go(to route: Route) {
        guard route != self.route else { return }
        backStack.append(self.route)
        withAnimation(Motion.panel) { self.route = route }
    }

    var canGoBack: Bool { !backStack.isEmpty }

    func goBack() {
        guard let previous = backStack.popLast() else { return }
        withAnimation(Motion.panel) { route = previous }
    }

    /// Swap the current screen without adding to Back — used when the
    /// thing on screen was just deleted.
    func replaceRoute(with route: Route) {
        backStack.removeAll { $0 == self.route }
        withAnimation(Motion.panel) { self.route = route }
    }

    func openHome() { go(to: .home) }

    /// Stands in for "a board" when there are none, so Workspace still opens
    /// (to its empty state).
    static let noBoardID = UUID(uuidString: "00000000-0000-0000-0000-00000000B0A2")!

    /// Workspace in the nav: the latest board, or the empty board screen.
    func openWorkspace() {
        if let first = store.recentBoards.first {
            open(board: first.id)
        } else {
            board.select(nil)
            go(to: .board(Self.noBoardID))
        }
    }

    func open(chat id: UUID) {
        self.chat.select(id)
        go(to: .chat(id))
    }

    func open(board id: UUID) {
        self.board.select(id)
        go(to: .board(id))
    }

    func openNotes(select id: UUID? = nil) {
        if let id { notes.select(id) }
        go(to: .notes)
    }

    /// Projects are Muse Pro.
    func openProjects() {
        guard requirePro() else { return }
        go(to: .projects)
    }

    func open(project id: UUID) {
        guard requirePro() else { return }
        projects.select(id)
        go(to: .project(id))
    }

    func open(_ hit: WorkspaceStore.SearchHit) {
        switch hit.kind {
        case .chat: open(chat: hit.id)
        case .board: open(board: hit.id)
        case .note: openNotes(select: hit.id)
        case .project: open(project: hit.id)
        }
        isSearchPresented = false
    }

    var isHomeRoute: Bool { route == .home }
    var isNotesRoute: Bool { route == .notes }

    var isBoardRoute: Bool {
        if case .board = route { return true }
        return false
    }

    var isChatRoute: Bool {
        if case .chat = route { return true }
        return false
    }

    var isProjectsRoute: Bool {
        if case .projects = route { return true }
        if case .project = route { return true }
        return false
    }

    /// Is this nav item the one showing?
    func isCurrent(_ item: Route) -> Bool {
        switch (item, route) {
        case (.home, .home): true
        case (.notes, .notes): true
        case (.projects, .projects), (.projects, .project): true
        case (.board, .board): true
        case (.chat, .chat): true
        default: false
        }
    }

    // MARK: Actions wired to menus and shortcuts

    /// Opens a fresh chat — but never stacks up empty ones: if there's
    /// already a chat with no messages, that one is reused (and any other
    /// empty chats are removed).
    func newChat(in projectID: UUID? = nil) {
        let empty = store.chats.filter { $0.messages.isEmpty }
        if var reuse = empty.first(where: { $0.projectID == projectID }) ?? empty.first {
            for extra in empty where extra.id != reuse.id {
                store.deleteChat(extra.id)
            }
            if reuse.projectID != projectID {
                reuse.projectID = projectID
                store.update(reuse)
            }
            if chat.chatID == reuse.id, isChatRoute { return }
            open(chat: reuse.id)
            askForRating()
            return
        }
        let created = store.createChat(projectID: projectID)
        open(chat: created.id)
        show(toast: "New chat started", systemImage: Icon.chat)
        askForRating()
    }

    func newBoard(in projectID: UUID? = nil) {
        guard allowCreate(.board) else { return }
        let created = store.createBoard(title: "Untitled board", projectID: projectID)
        open(board: created.id)
        show(toast: "New board created", systemImage: Icon.board)
    }

    func newNote(in projectID: UUID? = nil) {
        guard allowCreate(.note) else { return }
        let created = store.createNote(projectID: projectID)
        openNotes(select: created.id)
        show(toast: "New note created", systemImage: Icon.notes)
        askForRating()
    }

    /// Start a chat from the Home composer (or anywhere that hands over a prompt).
    /// `alreadyAllowed`: the caller has already spent the free question.
    func startChat(with prompt: String, attachments: [Attachment] = [], projectID: UUID? = nil, alreadyAllowed: Bool = false) {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !attachments.isEmpty else { return }
        guard alreadyAllowed || allowChatQuery() else { return }

        let firstLine = trimmed.split(separator: "\n").first.map { String($0.prefix(60)) }
        let title = firstLine ?? attachments.first?.name ?? "New chat"
        let created = store.createChat(title: title, projectID: projectID)
        open(chat: created.id)
        chat.send(trimmed, attachments: attachments, isOffline: isOffline, instructions: instructions(for: projectID))
    }

    // MARK: AI file consent

    /// Runs `send` at once when there are no files or the person has agreed
    /// before. Otherwise asks first; declining leaves the files unsent, and
    /// the alert comes back on the next send with files until they agree.
    func withFileConsent(for files: [Attachment], _ send: @escaping () -> Void) {
        guard !files.isEmpty, !defaults.bool(forKey: Keys.aiFileConsent) else {
            send()
            return
        }
        pendingFileSend = send
    }

    func agreeToFileConsent() {
        defaults.set(true, forKey: Keys.aiFileConsent)
        let send = pendingFileSend
        pendingFileSend = nil
        send?()
    }

    func declineFileConsent() {
        pendingFileSend = nil
    }

    /// The Home composer's send: its text and attachments, then clear it.
    func sendHomeComposer() {
        let text = home.composer
        let files = home.attachments
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !files.isEmpty else { return }
        withFileConsent(for: files) { [weak self] in self?.sendHomeComposerNow() }
    }

    private func sendHomeComposerNow() {
        let text = home.composer
        let files = home.attachments
        // Check before clearing, so a blocked message stays in the composer.
        guard allowChatQuery() else { return }
        home.composer = ""
        home.attachments = []
        home.selectedChip = nil
        startChat(with: text, attachments: files, alreadyAllowed: true)
    }

    // MARK: Muse Pro

    /// Free users get this many chat questions in total.
    static let freeChatQueries = 1

    var isPro: Bool { purchases.isPro }

    var freeChatQueriesLeft: Int {
        max(Self.freeChatQueries - defaults.integer(forKey: Keys.freeChatQueriesUsed), 0)
    }

    /// Every chat send asks here first. Pro: always. Free: spends the free
    /// question, then shows the premium screen instead of sending.
    func allowChatQuery() -> Bool {
        if isPro { return true }
        let used = defaults.integer(forKey: Keys.freeChatQueriesUsed)
        if used < Self.freeChatQueries {
            defaults.set(used + 1, forKey: Keys.freeChatQueriesUsed)
            return true
        }
        presentUpgrade()
        show(toast: "You've used your free question — Muse Pro unlocks unlimited chat", systemImage: Icon.brand)
        return false
    }

    enum FreeItem {
        case board, note
    }

    /// Free users can make this many boards and notes of their own.
    static let freeItemLimit = 1

    /// Creating (or duplicating) a board or note. Pro: always. Free: the
    /// first one is allowed, then the premium screen opens instead.
    func allowCreate(_ item: FreeItem) -> Bool {
        if isPro { return true }
        let key = item == .board ? Keys.freeBoardsCreated : Keys.freeNotesCreated
        let used = defaults.integer(forKey: key)
        if used < Self.freeItemLimit {
            defaults.set(used + 1, forKey: key)
            return true
        }
        presentUpgrade()
        show(
            toast: item == .board
                ? "Free includes one board — Muse Pro for unlimited boards"
                : "Free includes one note — Muse Pro for unlimited notes",
            systemImage: Icon.brand
        )
        return false
    }

    /// New project dialog — Pro only.
    func presentNewProject() {
        guard requirePro() else { return }
        projects.beginDraft()
        isNewProjectPresented = true
    }

    /// Saving and sharing are Pro. Free users see the premium screen instead.
    func requirePro() -> Bool {
        if isPro { return true }
        presentUpgrade()
        return false
    }

    /// At launch: check what the user owns and load the plans; show the
    /// premium screen if they aren't Pro.
    func startPurchases() async {
        await purchases.start()
        if !purchases.isPro && sheet == nil {
            presentUpgrade()
        }
    }

    func instructions(for projectID: UUID?) -> String? {
        guard let project = store.project(projectID), !project.instructions.isEmpty else { return nil }
        return project.instructions
    }

    func toggleSidebar() {
        withAnimation(Motion.panel) { isSidebarCollapsed.toggle() }
    }

    // MARK: Toasts

    func show(toast message: String, systemImage: String = "checkmark.circle") {
        withAnimation(Motion.appear) {
            toast = Toast(message: message, systemImage: systemImage)
        }
        let shown = toast?.id
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.6))
            guard let self, self.toast?.id == shown else { return }
            withAnimation(Motion.appear) { self.toast = nil }
        }
    }

    // MARK: Persistence

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            guard let self, !Task.isCancelled else { return }
            self.saveNow()
        }
    }

    func saveNow() {
        persistence.save(store.snapshot)
    }

    var storeLocation: String { persistence.storeLocation }

    /// Deletes every chat, board, note and project, and their stored files.
    func eraseWorkspace() {
        chat.select(nil)
        board.select(nil)
        notes.select(nil)
        projects.select(nil)
        store.projects = []
        store.chats = []
        store.notes = []
        store.boards = []
        for folder in ["Attachments", "Knowledge"] {
            try? FileManager.default.removeItem(at: FileService.rootFolder.appendingPathComponent(folder, isDirectory: true))
        }
        backStack.removeAll()
        route = .home
        saveNow()
        show(toast: "Workspace erased", systemImage: Icon.trash)
    }

    /// One-time clean-up: earlier builds seeded demo chats. Remove them —
    /// only when they're still the untouched demo (empty, or the original
    /// Billing thread) — so a chat the user wrote is never deleted.
    private static func removeSampleChats(from store: WorkspaceStore) {
        let emptyDemos: Set<String> = ["Q4 roadmap questions", "Clusters from the planning board", "Why is the build 4 minutes slower?"]
        let billingOpening = "We're moving billing off MySQL. What's the safest cutover, and what do we do if it goes wrong halfway?"
        store.chats.removeAll { chat in
            if emptyDemos.contains(chat.title) && chat.messages.isEmpty { return true }
            if chat.title == "Billing service → Postgres",
               chat.messages.first?.text == billingOpening,
               chat.messages.count <= 4 { return true }
            return false
        }
    }

    /// One-time clean-up: only one sample note ("Q4 themes, written up")
    /// stays. The others go — but only while their text is still the
    /// original, so a note the user edited is never deleted.
    private static func removeExtraSampleNotes(from store: WorkspaceStore) {
        let originals: [String: String] = [
            "Vendor contract — risky clauses": "What to ask legal\n\n§4.2 ties fees to an index with no cap — ask for a ceiling of CPI + 2%.\n§9.1 lets them re-price on 30 days' notice — ask for 90 and a right to exit.",
            "Standup — week 45": "Three blocked, one shipped. The retry queue spec is still unassigned.",
            "Onboarding copy, final pass": "Short welcome tested best with new accounts. Keep the two-line version and drop the tour.",
            "Retro — October": "What slowed us down: review queues and a flaky staging database. Two changes agreed."
        ]
        store.notes.removeAll { note in
            guard let original = originals[note.title] else { return false }
            return note.body.trimmingCharacters(in: .whitespacesAndNewlines) == original
        }
    }

    /// One-time repair: a build removed the sample content (and new
    /// workspaces started empty). Add back any sample item that's missing,
    /// matched by title, leaving everything the user made untouched.
    private static func restoreSampleContent(into store: WorkspaceStore) {
        let sample = SampleData.snapshot()
        // Projects first, so restored items can point at them.
        var projectIDs: [UUID: UUID] = [:]
        for project in sample.projects {
            if let existing = store.projects.first(where: { $0.name == project.name }) {
                projectIDs[project.id] = existing.id
            } else {
                store.projects.append(project)
                projectIDs[project.id] = project.id
            }
        }
        func mapped(_ id: UUID?) -> UUID? { id.flatMap { projectIDs[$0] } }
        for var board in sample.boards where !store.boards.contains(where: { $0.title == board.title }) {
            board.projectID = mapped(board.projectID)
            store.boards.append(board)
        }
        for var note in sample.notes where !store.notes.contains(where: { $0.title == note.title }) {
            note.projectID = mapped(note.projectID)
            store.notes.append(note)
        }
        for var chat in sample.chats where !store.chats.contains(where: { $0.title == chat.title }) {
            chat.projectID = mapped(chat.projectID)
            store.chats.append(chat)
        }
        if !store.projects.contains(where: \.isPinned),
           let index = store.projects.firstIndex(where: { $0.name == "Billing rewrite" }) {
            store.projects[index].isPinned = true
        }
    }
}
