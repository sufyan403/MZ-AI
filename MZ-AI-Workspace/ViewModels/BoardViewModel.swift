//
//  BoardViewModel.swift
//  MZ-AI-Workspace
//
//  The board half of the app: tools, selection, dragging, zoom, and the
//  Muse panel that reads the board and writes it to a note.
//

import SwiftUI
import Observation

/// Anything on the canvas that can be selected and deleted.
enum BoardSelection: Hashable {
    case item(UUID)
    case frame(UUID)
    case comment(UUID)
    case stroke(UUID)
    case connector(UUID)
}

@MainActor
@Observable
final class BoardViewModel {

    private let store: WorkspaceStore

    private(set) var boardID: UUID?
    var tool: BoardTool = .sticky {
        didSet { if tool != .connector { connectorStartID = nil } }
    }
    var selection: BoardSelection?
    var editingItemID: UUID?
    var zoom: Double = 0.8
    var isMusePanelExpanded = true
    var isReadingBoard = false
    /// Live drag offset, so a sticky follows the cursor without a store write per frame.
    var dragOffset: CGSize = .zero
    /// The connector tool's first click.
    var connectorStartID: UUID?
    /// The comment whose thread is open.
    var openCommentID: UUID?
    /// The pen line being drawn, in board coordinates.
    var liveStroke: [CGPoint] = []
    /// The arrow being dragged out with the Arrow tool.
    var liveArrow: (from: CGPoint, to: CGPoint)?
    /// Arrowheads new arrows and connectors get.
    var arrowEnds: ConnectorEnds = .end
    /// Colour new stickies and pen strokes use.
    var stickyColor: StickyColor = .sand
    var penColorHex: String = "6FA8FF"


    init(store: WorkspaceStore) {
        self.store = store
    }

    var board: Board? { store.board(boardID) }
    var project: Project? { store.project(board?.projectID) }

    /// Kept for the views that think in items.
    var selectedItemID: UUID? {
        get { if case .item(let id) = selection { id } else { nil } }
        set { selection = newValue.map { .item($0) } }
    }

    var selectedItem: BoardItem? {
        guard let selectedItemID else { return nil }
        return board?.items.first { $0.id == selectedItemID }
    }

    func select(_ id: UUID?) {
        guard id != boardID else { return }
        boardID = id
        selection = nil
        editingItemID = nil
        connectorStartID = nil
        openCommentID = nil
        liveStroke = []
        dragOffset = .zero
    }

    func clearSelection() {
        selection = nil
        editingItemID = nil
        openCommentID = nil
    }

    private func mutate(_ change: (inout Board) -> Void) {
        guard var board = self.board else { return }
        change(&board)
        store.update(board)
    }

    // MARK: - Placing (what a click on empty canvas does per tool)

    func place(at point: CGPoint) {
        switch tool {
        case .sticky: addSticky(at: point, color: stickyColor)
        case .text: addItem(.text, at: point)
        case .shape: addItem(.decision, at: point)
        case .frame: addFrame(at: point)
        case .comment: addComment(at: point)
        case .select, .pen, .arrow, .connector:
            clearSelection()
            connectorStartID = nil
        }
    }

    // MARK: - Items

    func addSticky(at point: CGPoint, color: StickyColor = .sand) {
        let item = BoardItem(
            text: "",
            color: color,
            position: CGPoint(x: point.x - Metric.stickyWidth / 2, y: point.y - Metric.stickyHeight / 2),
            rotation: Double.random(in: -4...4)
        )
        mutate { $0.items.append(item) }
        selection = .item(item.id)
        editingItemID = item.id
        tool = .select
    }

    func addItem(_ kind: BoardItemKind, at point: CGPoint) {
        let size = kind == .text ? CGSize(width: 240, height: 44) : CGSize(width: 300, height: 72)
        let item = BoardItem(
            kind: kind,
            text: "",
            position: CGPoint(x: point.x - size.width / 2, y: point.y - size.height / 2),
            size: size
        )
        mutate { $0.items.append(item) }
        selection = .item(item.id)
        editingItemID = item.id
        tool = .select
    }

    /// The connector tool, or plain selection, when an item is clicked.
    func tap(item: BoardItem) {
        guard tool == .connector else {
            selection = .item(item.id)
            if editingItemID != item.id { editingItemID = nil }
            return
        }
        if let start = connectorStartID, start != item.id {
            connect(start, to: item.id)
            connectorStartID = nil
        } else {
            connectorStartID = item.id
        }
    }

    private func connect(_ from: UUID, to: UUID) {
        guard let board, let a = board.center(of: from), let b = board.center(of: to) else { return }
        // One line per pair is enough.
        let exists = board.connectors.contains {
            ($0.fromItemID == from && $0.toItemID == to) || ($0.fromItemID == to && $0.toItemID == from)
        }
        guard !exists else { return }
        let connector = BoardConnector(from: a, to: b, fromItemID: from, toItemID: to, ends: arrowEnds)
        mutate { $0.connectors.append(connector) }
        selection = .connector(connector.id)
    }

    func move(_ item: BoardItem, by offset: CGSize) {
        mutate { board in
            guard let index = board.items.firstIndex(where: { $0.id == item.id }) else { return }
            board.items[index].position = CGPoint(
                x: item.position.x + offset.width,
                y: item.position.y + offset.height
            )
            board.items[index].cluster = nil
        }
    }

    func setText(_ text: String, for item: BoardItem) {
        mutate { board in
            guard let index = board.items.firstIndex(where: { $0.id == item.id }) else { return }
            board.items[index].text = text
        }
    }

    func recolor(_ item: BoardItem, to color: StickyColor) {
        stickyColor = color
        mutate { board in
            guard let index = board.items.firstIndex(where: { $0.id == item.id }) else { return }
            board.items[index].color = color
        }
    }

    func duplicate(_ item: BoardItem) {
        var copy = item
        copy.id = UUID()
        copy.position = CGPoint(x: item.position.x + 24, y: item.position.y + 24)
        copy.cluster = nil
        mutate { $0.items.append(copy) }
        selection = .item(copy.id)
    }

    func delete(_ item: BoardItem) {
        mutate { board in
            board.items.removeAll { $0.id == item.id }
            board.connectors.removeAll { $0.fromItemID == item.id || $0.toItemID == item.id }
        }
        if selection == .item(item.id) { selection = nil }
        if editingItemID == item.id { editingItemID = nil }
    }

    // MARK: - Frames

    func addFrame(at point: CGPoint) {
        let frame = ClusterFrame(
            title: "Frame",
            origin: CGPoint(x: point.x - 180, y: point.y - 120),
            size: CGSize(width: 360, height: 240),
            tintHex: "9CC6FF",
            isUserFrame: true
        )
        mutate { $0.clusters.append(frame) }
        selection = .frame(frame.id)
        tool = .select
    }

    func moveFrame(_ frame: ClusterFrame, by offset: CGSize) {
        mutate { board in
            guard let index = board.clusters.firstIndex(where: { $0.id == frame.id }) else { return }
            board.clusters[index].origin = CGPoint(
                x: frame.origin.x + offset.width,
                y: frame.origin.y + offset.height
            )
        }
    }

    // MARK: - Moving a frame with what's inside it

    /// What a frame carries while it's dragged, and how far it has gone.
    struct FrameDrag {
        var frameID: UUID
        var itemIDs: Set<UUID>
        var commentIDs: Set<UUID>
        var strokeIDs: Set<UUID>
        var connectorIDs: Set<UUID>
        var offset: CGSize = .zero
    }

    var frameDrag: FrameDrag?

    /// Live offset for anything riding along with a dragged frame.
    func dragOffset(item id: UUID) -> CGSize {
        guard let frameDrag, frameDrag.itemIDs.contains(id) else { return .zero }
        return frameDrag.offset
    }

    func dragOffset(comment id: UUID) -> CGSize {
        guard let frameDrag, frameDrag.commentIDs.contains(id) else { return .zero }
        return frameDrag.offset
    }

    func dragOffset(stroke id: UUID) -> CGSize {
        guard let frameDrag, frameDrag.strokeIDs.contains(id) else { return .zero }
        return frameDrag.offset
    }

    func dragOffset(frame id: UUID) -> CGSize {
        guard let frameDrag, frameDrag.frameID == id else { return .zero }
        return frameDrag.offset
    }

    func dragOffset(connector id: UUID) -> CGSize {
        guard let frameDrag, frameDrag.connectorIDs.contains(id) else { return .zero }
        return frameDrag.offset
    }

    func dragFrame(_ frame: ClusterFrame, by offset: CGSize) {
        if frameDrag?.frameID != frame.id {
            guard let board else { return }
            let area = CGRect(origin: frame.origin, size: frame.size)
            func inside(_ point: CGPoint) -> Bool { area.contains(point) }
            let strokes = board.allStrokes.filter { stroke in stroke.points.allSatisfy(inside) }
            frameDrag = FrameDrag(
                frameID: frame.id,
                itemIDs: Set(board.items.filter { inside(CGPoint(x: $0.position.x + $0.size.width / 2, y: $0.position.y + $0.size.height / 2)) }.map(\.id)),
                commentIDs: Set(board.comments.filter { inside(CGPoint(x: $0.position.x + 17, y: $0.position.y + 17)) }.map(\.id)),
                strokeIDs: Set(strokes.map(\.id)),
                connectorIDs: Set(board.connectors.filter { connector in
                    (connector.fromItemID != nil || inside(connector.from)) && (connector.toItemID != nil || inside(connector.to))
                        && (connector.fromItemID == nil || connector.toItemID == nil)
                }.map(\.id))
            )
            selection = .frame(frame.id)
        }
        frameDrag?.offset = offset
    }

    func endFrameDrag(_ frame: ClusterFrame, by offset: CGSize) {
        guard let drag = frameDrag, drag.frameID == frame.id else {
            moveFrame(frame, by: offset)
            return
        }
        frameDrag = nil
        let dx = offset.width, dy = offset.height
        func shift(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x + dx, y: point.y + dy) }
        mutate { board in
            if let index = board.clusters.firstIndex(where: { $0.id == frame.id }) {
                board.clusters[index].origin = shift(board.clusters[index].origin)
            }
            for index in board.items.indices where drag.itemIDs.contains(board.items[index].id) {
                board.items[index].position = shift(board.items[index].position)
            }
            for index in board.comments.indices where drag.commentIDs.contains(board.comments[index].id) {
                board.comments[index].position = shift(board.comments[index].position)
            }
            if var strokes = board.strokes {
                for index in strokes.indices where drag.strokeIDs.contains(strokes[index].id) {
                    strokes[index].points = strokes[index].points.map(shift)
                }
                board.strokes = strokes
            }
            for index in board.connectors.indices where drag.connectorIDs.contains(board.connectors[index].id) {
                if board.connectors[index].fromItemID == nil { board.connectors[index].from = shift(board.connectors[index].from) }
                if board.connectors[index].toItemID == nil { board.connectors[index].to = shift(board.connectors[index].to) }
            }
        }
    }

    // MARK: - Moving drawings and arrows

    func moveStroke(_ id: UUID, by offset: CGSize) {
        mutate { board in
            guard var strokes = board.strokes, let index = strokes.firstIndex(where: { $0.id == id }) else { return }
            strokes[index].points = strokes[index].points.map { CGPoint(x: $0.x + offset.width, y: $0.y + offset.height) }
            board.strokes = strokes
        }
    }

    /// Drags a whole arrow: its loose ends move, attached ends stay on their items.
    func moveConnector(_ id: UUID, by offset: CGSize) {
        mutate { board in
            guard let index = board.connectors.firstIndex(where: { $0.id == id }) else { return }
            if board.connectors[index].fromItemID == nil {
                board.connectors[index].from.x += offset.width
                board.connectors[index].from.y += offset.height
            }
            if board.connectors[index].toItemID == nil {
                board.connectors[index].to.x += offset.width
                board.connectors[index].to.y += offset.height
            }
        }
    }

    /// Drops one end of an arrow at a point; over an item, it attaches there.
    func moveConnectorEnd(_ id: UUID, isStart: Bool, to point: CGPoint) {
        guard let board, let connector = board.connectors.first(where: { $0.id == id }) else { return }
        var target = item(at: point)?.id
        let other = isStart ? connector.toItemID : connector.fromItemID
        if target == other { target = nil }
        mutate { board in
            guard let index = board.connectors.firstIndex(where: { $0.id == id }) else { return }
            if isStart {
                board.connectors[index].from = point
                board.connectors[index].fromItemID = target
            } else {
                board.connectors[index].to = point
                board.connectors[index].toItemID = target
            }
        }
    }

    func resizeFrame(_ frame: ClusterFrame, by offset: CGSize) {
        mutate { board in
            guard let index = board.clusters.firstIndex(where: { $0.id == frame.id }) else { return }
            board.clusters[index].size = CGSize(
                width: max(140, frame.size.width + offset.width),
                height: max(90, frame.size.height + offset.height)
            )
        }
    }

    func renameFrame(_ id: UUID, to title: String) {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        mutate { board in
            guard let index = board.clusters.firstIndex(where: { $0.id == id }) else { return }
            board.clusters[index].title = clean
        }
    }

    func deleteFrame(_ id: UUID) {
        mutate { $0.clusters.removeAll { $0.id == id } }
        if selection == .frame(id) { selection = nil }
    }

    // MARK: - Comments

    func addComment(at point: CGPoint) {
        let comment = BoardComment(
            authorName: "You",
            authorColorHex: "333B4D",
            position: CGPoint(x: point.x - 17, y: point.y - 34),
            replyCount: 0,
            replies: []
        )
        mutate { $0.comments.append(comment) }
        selection = .comment(comment.id)
        openCommentID = comment.id
        tool = .select
    }

    func reply(to commentID: UUID, text: String, author: String = "You") {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        mutate { board in
            guard let index = board.comments.firstIndex(where: { $0.id == commentID }) else { return }
            var replies = board.comments[index].replies ?? []
            replies.append(CommentReply(authorName: author, text: clean))
            board.comments[index].replies = replies
            board.comments[index].replyCount += 1
        }
    }

    func toggleResolved(_ commentID: UUID) {
        mutate { board in
            guard let index = board.comments.firstIndex(where: { $0.id == commentID }) else { return }
            board.comments[index].isResolved = !(board.comments[index].isResolved ?? false)
        }
    }

    func moveComment(_ comment: BoardComment, by offset: CGSize) {
        mutate { board in
            guard let index = board.comments.firstIndex(where: { $0.id == comment.id }) else { return }
            board.comments[index].position = CGPoint(
                x: comment.position.x + offset.width,
                y: comment.position.y + offset.height
            )
        }
    }

    func deleteComment(_ id: UUID) {
        mutate { $0.comments.removeAll { $0.id == id } }
        if openCommentID == id { openCommentID = nil }
        if selection == .comment(id) { selection = nil }
    }

    // MARK: - Pen

    func continueStroke(to point: CGPoint) {
        // Skip points closer than 2pt — keeps saved strokes small.
        if let last = liveStroke.last, hypot(last.x - point.x, last.y - point.y) < 2 { return }
        liveStroke.append(point)
    }

    func endStroke() {
        defer { liveStroke = [] }
        guard liveStroke.count > 1 else { return }
        let stroke = BoardStroke(points: liveStroke, colorHex: penColorHex)
        mutate { board in
            var strokes = board.strokes ?? []
            strokes.append(stroke)
            board.strokes = strokes
        }
    }

    func deleteStroke(_ id: UUID) {
        mutate { $0.strokes?.removeAll { $0.id == id } }
        if selection == .stroke(id) { selection = nil }
    }

    func clearStrokes() {
        mutate { $0.strokes = [] }
    }

    // MARK: - Arrows

    func dragArrow(from start: CGPoint, to end: CGPoint) {
        liveArrow = (start, end)
    }

    /// The arrow being dragged, snapped to the items under its two ends.
    var liveConnector: BoardConnector? {
        guard let (start, end) = liveArrow else { return nil }
        let fromItem = item(at: start)
        var toItem = item(at: end)
        if toItem?.id == fromItem?.id { toItem = nil }
        return BoardConnector(from: start, to: end, fromItemID: fromItem?.id, toItemID: toItem?.id, ends: arrowEnds)
    }

    /// Ends an Arrow-tool drag. Either end that lands on an item attaches to it,
    /// so the arrow follows that item when it moves.
    func endArrow() {
        defer { liveArrow = nil }
        guard let connector = liveConnector else { return }
        let long = hypot(connector.to.x - connector.from.x, connector.to.y - connector.from.y) > 12
        // A short drag still counts when it joins two different items.
        guard long || (connector.fromItemID != nil && connector.toItemID != nil) else { return }
        if let from = connector.fromItemID, let to = connector.toItemID,
           board?.connectors.contains(where: { $0.fromItemID == from && $0.toItemID == to }) == true {
            return
        }
        mutate { $0.connectors.append(connector) }
        selection = .connector(connector.id)
    }

    /// The topmost item under a board point.
    func item(at point: CGPoint) -> BoardItem? {
        board?.items.last { CGRect(origin: $0.position, size: $0.size).contains(point) }
    }

    func setEnds(_ ends: ConnectorEnds, for connectorID: UUID) {
        arrowEnds = ends
        mutate { board in
            guard let index = board.connectors.firstIndex(where: { $0.id == connectorID }) else { return }
            board.connectors[index].ends = ends
        }
    }

    func reverse(_ connectorID: UUID) {
        mutate { board in
            guard let index = board.connectors.firstIndex(where: { $0.id == connectorID }) else { return }
            var connector = board.connectors[index]
            swap(&connector.from, &connector.to)
            swap(&connector.fromItemID, &connector.toItemID)
            board.connectors[index] = connector
        }
    }

    // MARK: - Clearing

    var isEmpty: Bool {
        guard let board else { return true }
        return board.items.isEmpty && board.connectors.isEmpty && board.clusters.isEmpty
            && board.comments.isEmpty && board.allStrokes.isEmpty
    }

    /// Removes everything on the board, and Muse's reading of it.
    func clearBoard() {
        mutate { board in
            board.items = []
            board.connectors = []
            board.clusters = []
            board.comments = []
            board.strokes = []
            board.summary = nil
        }
        clearSelection()
        connectorStartID = nil
    }

    // MARK: - Connectors

    func deleteConnector(_ id: UUID) {
        mutate { $0.connectors.removeAll { $0.id == id } }
        if selection == .connector(id) { selection = nil }
    }

    // MARK: - Delete key

    func deleteSelection() {
        guard editingItemID == nil, let selection else { return }
        switch selection {
        case .item(let id):
            if let item = board?.items.first(where: { $0.id == id }) { delete(item) }
        case .frame(let id): deleteFrame(id)
        case .comment(let id): deleteComment(id)
        case .stroke(let id): deleteStroke(id)
        case .connector(let id): deleteConnector(id)
        }
    }

    // MARK: - Board

    func rename(to title: String) {
        guard var board = self.board, !title.isEmpty else { return }
        board.title = title
        store.update(board)
    }

    func toggleStar() {
        guard var board = self.board else { return }
        board.isStarred.toggle()
        store.update(board)
    }

    // MARK: - Zoom

    /// Mirrors the canvas scroll view's magnification (for the % label).
    var zoomLabel: String { "\(Int((zoom * 100).rounded()))%" }

    /// The rectangle holding every item, frame, comment and stroke.
    var contentBounds: CGRect? {
        guard let board else { return nil }
        var rects: [CGRect] = board.items.map { CGRect(origin: $0.position, size: $0.size) }
        rects += board.clusters.map { CGRect(origin: CGPoint(x: $0.origin.x, y: $0.origin.y - 24), size: CGSize(width: $0.size.width, height: $0.size.height + 24)) }
        rects += board.comments.map { CGRect(origin: $0.position, size: CGSize(width: 34, height: 34)) }
        for stroke in board.allStrokes {
            let xs = stroke.points.map(\.x), ys = stroke.points.map(\.y)
            if let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() {
                rects.append(CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY))
            }
        }
        guard let first = rects.first else { return nil }
        return rects.dropFirst().reduce(first) { $0.union($1) }
    }

    // MARK: - Muse on the board

    /// Reads the board locally: stickies grouped by colour, each group named
    /// after its most telling word. A connected model replaces this with a
    /// real reading — the panel and the note flow stay the same.
    func readBoard() {
        guard let board, board.stickyCount > 0 else { return }
        isReadingBoard = true
        let summary = Self.localSummary(of: board)
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            guard let self else { return }
            self.mutate { $0.summary = summary }
            self.isReadingBoard = false
            withAnimation(Motion.panel) { self.isMusePanelExpanded = true }
        }
    }

    /// "Ask Muse": read the board if it hasn't been, otherwise group it.
    func askMuse() {
        withAnimation(Motion.panel) { isMusePanelExpanded = true }
        if board?.summary == nil { readBoard() } else { groupOnBoard() }
    }

    /// Lays the stickies out in one dashed frame per theme.
    func groupOnBoard() {
        guard var board = self.board else { return }
        if board.summary == nil { board.summary = Self.localSummary(of: board) }
        guard let themes = board.summary?.themes, !themes.isEmpty else { return }
        isReadingBoard = true

        // Which theme each sticky belongs to: keep a valid one, else by colour.
        let colorOrder = Self.colorGroups(of: board).map(\.color)
        for index in board.items.indices where board.items[index].kind == .sticky {
            if let cluster = board.items[index].cluster, themes.contains(cluster) { continue }
            let colorIndex = colorOrder.firstIndex(of: board.items[index].color) ?? index
            board.items[index].cluster = themes[colorIndex % themes.count]
        }

        // Grid: two stickies across per frame, frames side by side.
        let tints = ["9CC6FF", "F2D98D", "F3A7C8", "A9E5C8", "A99BF5", "5CC8F2"]
        let columnWidth = Metric.stickyWidth + 18
        let rowHeight = Metric.stickyHeight + 18
        let frameWidth = columnWidth * 2 + 22
        var frames: [ClusterFrame] = []
        for (themeIndex, theme) in themes.enumerated() {
            let members = board.items.indices.filter { board.items[$0].kind == .sticky && board.items[$0].cluster == theme }
            let rows = max(1, Int((Double(members.count) / 2).rounded(.up)))
            let origin = CGPoint(x: 120 + CGFloat(themeIndex) * (frameWidth + 36), y: 120)
            frames.append(ClusterFrame(
                title: theme,
                origin: origin,
                size: CGSize(width: frameWidth, height: CGFloat(rows) * rowHeight + 22),
                tintHex: tints[themeIndex % tints.count]
            ))
            for (slot, itemIndex) in members.enumerated() {
                board.items[itemIndex].position = CGPoint(
                    x: origin.x + 14 + CGFloat(slot % 2) * columnWidth,
                    y: origin.y + 14 + CGFloat(slot / 2) * rowHeight
                )
                board.items[itemIndex].rotation = Double.random(in: -2...2)
            }
        }
        // Muse's frames are replaced; the user's own frames stay.
        board.clusters = board.clusters.filter { $0.isUserFrame == true } + frames
        withAnimation(Motion.panel) { store.update(board) }

        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            self?.isReadingBoard = false
        }
    }

    @discardableResult
    func writeToNote() -> Note? {
        guard var board = self.board else { return nil }
        if board.summary == nil {
            board.summary = Self.localSummary(of: board)
            store.update(board)
        }
        return store.makeNote(from: board)
    }

    // MARK: - Local reading

    private struct ColorGroup {
        var color: StickyColor
        var texts: [String]
    }

    private static func colorGroups(of board: Board) -> [ColorGroup] {
        let stickies = board.items.filter { $0.kind == .sticky }
        var groups: [ColorGroup] = []
        for sticky in stickies {
            if let index = groups.firstIndex(where: { $0.color == sticky.color }) {
                groups[index].texts.append(sticky.text)
            } else {
                groups.append(ColorGroup(color: sticky.color, texts: [sticky.text]))
            }
        }
        return groups.sorted { $0.texts.count > $1.texts.count }
    }

    private static let stopWords: Set<String> = [
        "the", "and", "for", "with", "that", "this", "from", "into", "have", "has", "are", "was", "were",
        "our", "your", "their", "they", "them", "not", "but", "all", "any", "can", "will", "should",
        "would", "could", "about", "when", "what", "which", "who", "how", "why", "there", "here", "then",
        "than", "too", "very", "just", "more", "most", "some", "each", "only", "also", "out", "one", "two",
        "need", "needs", "make", "made", "get", "got", "still", "until", "nobody", "nothing", "no"
    ]

    static func localSummary(of board: Board) -> BoardSummary {
        let groups = colorGroups(of: board)
        var used: Set<String> = []
        let themes: [String] = groups.map { group in
            var counts: [String: Int] = [:]
            for text in group.texts {
                for word in text.lowercased().split(whereSeparator: { !$0.isLetter }) where word.count > 3 {
                    let token = String(word)
                    guard !stopWords.contains(token) else { continue }
                    counts[token, default: 0] += 1
                }
            }
            let best = counts
                .filter { !used.contains($0.key) }
                .sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
                .first?.key
            let name = best.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? group.color.title
            used.insert(name.lowercased())
            return name
        }

        let total = groups.reduce(0) { $0 + $1.texts.count }
        let empty = groups.reduce(0) { $0 + $1.texts.filter(\.isEmpty).count }
        var headline = "\(total) stickies in \(themes.count) theme\(themes.count == 1 ? "" : "s")"
        if let biggest = groups.first, let name = themes.first {
            headline += " — \(name) is the largest, with \(biggest.texts.count)."
        } else {
            headline += "."
        }
        if empty > 0 { headline += " \(empty) still blank." }
        return BoardSummary(headline: headline, themes: themes)
    }
}
