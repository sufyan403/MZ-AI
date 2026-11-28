//
//  BoardView.swift
//  MZ-AI-Workspace
//
//  The board half of the app: sticky notes, text, shapes, frames, arrows,
//  connectors, pen strokes, comment threads and live cursors on a canvas that
//  zooms and scrolls like any Mac document (NSScrollView magnification) —
//  with Muse reading the board and turning it into a note, and every board
//  listed in a panel on the right.
//

import SwiftUI

struct BoardView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme
    var theme: MuseTheme

    @State private var canvas = CanvasController()
    @State private var panStart: CGSize?
    @State private var isConfirmingClear = false
    @AppStorage("board.showsBoardsPanel") private var showsBoardsPanel = true

    private var vm: BoardViewModel { app.board }

    /// The board's drawing area, in board coordinates.
    static let canvasSize = CGSize(width: 4_000, height: 3_000)

    var body: some View {
        VStack(spacing: 0) {
            header
            HStack(spacing: 0) {
                Group {
                    if let board = vm.board {
                        canvasArea(board)
                    } else {
                        EmptyHero(
                            title: app.store.boards.isEmpty ? "No boards yet" : "No board open",
                            message: app.store.boards.isEmpty
                                ? "A board is a canvas for stickies, arrows and sketches. Muse can read it and write it up as a note."
                                : "Pick a board on the right, or start a new one.",
                            theme: theme,
                            primary: .init(title: "New board", systemImage: Icon.plus) { app.newBoard() }
                        )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if showsBoardsPanel {
                    BoardsPanel(theme: theme)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .animation(Motion.panel, value: showsBoardsPanel)
        }
        .onAppear(perform: configureCanvas)
        .confirmationDialog(
            "Clear “\(vm.board?.title ?? "this board")”?",
            isPresented: $isConfirmingClear
        ) {
            Button("Clear Board", role: .destructive) {
                vm.clearBoard()
                app.show(toast: "Board cleared", systemImage: Icon.trash)
            }
        } message: {
            Text("Every sticky, shape, arrow, drawing, frame and comment is removed. This can't be undone.")
        }
    }

    // MARK: Header

    private var header: some View {
        ScreenHeader(theme: theme) {
            HStack(spacing: 10) {
                if app.canGoBack {
                    IconButton(systemImage: Icon.chevronLeft, label: "Back", theme: theme, size: 28) { app.goBack() }
                }
                Breadcrumb(trail: ["Workspace", vm.board?.title ?? "Board"], theme: theme)
                    .onTapGesture(count: 2) {
                        if let id = vm.board?.id { app.renameBoard(id) }
                    }
                    .help("Double-click to rename")
                if vm.board != nil {
                    PlainIconButton(
                        systemImage: (vm.board?.isStarred ?? false) ? Icon.starFilled : Icon.star,
                        label: (vm.board?.isStarred ?? false) ? "Unstar this board" : "Star this board",
                        theme: theme,
                        isActive: vm.board?.isStarred ?? false
                    ) {
                        vm.toggleStar()
                    }
                }
                if let project = vm.project {
                    ProjectChip(project: project, theme: theme) { app.open(project: project.id) }
                }
            }
        } trailing: {
            HStack(spacing: 10) {
                if let board = vm.board {
                    IconButton(systemImage: Icon.trash, label: "Clear board", theme: theme) {
                        isConfirmingClear = true
                    }
                    .disabled(vm.isEmpty)
                    .opacity(vm.isEmpty ? 0.45 : 1)
                    ShareMenu(
                        theme: theme,
                        title: board.title,
                        markdown: MarkdownExport.board(board),
                        onCopy: { app.copyBoard(board.id) },
                        onExport: { app.exportBoard(board.id) }
                    )
                    MoreMenu(theme: theme) {
                        Button("Rename…") { app.renameBoard(board.id) }
                        Button("Duplicate") { app.duplicateBoard(board.id) }
                        MoveToProjectMenu(currentProjectID: board.projectID) { app.moveBoard(board.id, to: $0) }
                        Divider()
                        Button("Write It to a Note") { writeNote() }
                        Button("Clear Drawings") { vm.clearStrokes() }
                            .disabled(board.allStrokes.isEmpty)
                        Button("Clear Board…") { isConfirmingClear = true }
                            .disabled(vm.isEmpty)
                        Button("Export as Markdown…") { app.exportBoard(board.id) }
                        Divider()
                        Button("Delete Board", role: .destructive) { app.deleteBoard(board.id) }
                    }
                    AccentButton(
                        title: "Ask Muse",
                        systemImage: Icon.brand,
                        theme: theme,
                        height: 32,
                        fullWidth: false,
                        radius: 9
                    ) {
                        if board.stickyCount == 0 {
                            app.show(toast: "Add a few stickies first — Muse reads stickies", systemImage: Icon.toolSticky)
                        } else {
                            vm.askMuse()
                        }
                    }
                }
                IconButton(
                    systemImage: "sidebar.right",
                    label: showsBoardsPanel ? "Hide boards" : "Show all boards",
                    theme: theme,
                    tint: showsBoardsPanel ? theme.accent : nil
                ) {
                    showsBoardsPanel.toggle()
                }
            }
        }
    }

    private func writeNote() {
        guard app.requirePro() else { return }
        if let note = vm.writeToNote() {
            app.askForRating()
            app.openNotes(select: note.id)
            app.show(toast: "Board written to “\(note.title)”", systemImage: Icon.notes)
        }
    }

    // MARK: Canvas

    private func canvasArea(_ board: Board) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                theme.canvasFill
                CanvasGround(controller: canvas, theme: theme)

                // Empty canvas (screen space): click places with the current
                // tool, drag pans.
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(canvasDrag)
                    .onTapGesture(count: 1, coordinateSpace: .local) { location in
                        vm.place(at: canvas.toBoard(location))
                    }

                // The board, scaled and moved by the controller.
                Color.clear
                    .allowsHitTesting(false)
                    .overlay(alignment: .topLeading) {
                        CanvasTransform(controller: canvas) {
                            boardContent(board)
                        }
                    }

                // Arrow and pen draw over everything, so a drag that starts or
                // ends on a sticky draws instead of moving it.
                if vm.tool == .arrow || vm.tool == .pen {
                    Color.clear
                        .contentShape(Rectangle())
                        .gesture(canvasDrag)
                }

                CanvasEventCatcher(controller: canvas)
                    .allowsHitTesting(false)

                commentThread(board)

                HStack(alignment: .center, spacing: 10) {
                    BoardToolbar(theme: theme, tool: vm.tool) { tool in
                        withAnimation(Motion.select) { vm.tool = tool }
                    }
                    if [.sticky, .pen, .arrow, .connector].contains(vm.tool) {
                        toolOptions
                            .transition(.opacity.combined(with: .move(edge: .leading)))
                    }
                }
                .padding(.leading, 18)
                .frame(height: proxy.size.height, alignment: .center)
                .animation(Motion.select, value: vm.tool)

                toolHint
                    .frame(width: proxy.size.width, alignment: .top)
                    .padding(.top, 14)

                ZoomControl(
                    theme: theme,
                    label: vm.zoomLabel,
                    onOut: { canvas.zoomOut() },
                    onIn: { canvas.zoomIn() },
                    onFit: { canvas.fit(vm.contentBounds) },
                    onActual: { canvas.zoom(to: 1) }
                )
                .padding(.leading, 110)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottomLeading)

                if board.summary != nil || vm.isReadingBoard {
                    MusePanel(
                        summary: board.summary,
                        theme: theme,
                        isExpanded: vm.isMusePanelExpanded,
                        isWorking: vm.isReadingBoard,
                        onToggle: { withAnimation(Motion.panel) { vm.isMusePanelExpanded.toggle() } },
                        onWriteNote: writeNote,
                        onGroup: { vm.groupOnBoard() },
                        onReread: { vm.readBoard() }
                    )
                    .padding(20)
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottomTrailing)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
            .onAppear {
                canvas.viewport = proxy.size
                canvas.show(vm.contentBounds, zoom: 0.8)
            }
            .onChange(of: proxy.size) { _, size in canvas.viewport = size }
            .onChange(of: board.id) { _, _ in canvas.show(vm.contentBounds, zoom: 0.8) }
        }
        .animation(Motion.panel, value: board.summary)
        .animation(Motion.panel, value: vm.isReadingBoard)
    }

    /// The open comment's thread, as a card beside its pin (screen space, so
    /// it stays readable at any zoom).
    @ViewBuilder
    private func commentThread(_ board: Board) -> some View {
        if let id = vm.openCommentID, let comment = board.comments.first(where: { $0.id == id }) {
            let pin = canvas.toScreen(comment.position)
            let width: CGFloat = 300
            let x = min(max(pin.x + 34 * canvas.zoom + 10, 12), canvas.viewport.width - width - 12)
            let y = min(max(pin.y - 10, 12), max(canvas.viewport.height - 360, 12))
            CommentThreadView(
                comment: comment,
                theme: theme,
                onReply: { vm.reply(to: comment.id, text: $0) },
                onResolve: { vm.toggleResolved(comment.id) },
                onDelete: { vm.deleteComment(comment.id) },
                onClose: { vm.openCommentID = nil }
            )
            .glassPopover(theme, radius: 16)
            .offset(x: x, y: y)
            .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topLeading)))
            .id(comment.id)
        }
    }

    /// Hooks zoom changes and the board's keyboard shortcuts up.
    private func configureCanvas() {
        let vm = self.vm
        let canvas = self.canvas
        canvas.onZoomChange = { vm.zoom = Double($0) }
        canvas.onKey = { event in
            guard vm.editingItemID == nil else { return false }
            switch event.keyCode {
            case 51, 117: // delete, forward delete
                guard vm.selection != nil else { return false }
                vm.deleteSelection()
                return true
            case 53: // escape
                vm.clearSelection()
                vm.connectorStartID = nil
                withAnimation(Motion.select) { vm.tool = .select }
                return true
            default:
                break
            }
            guard let character = event.charactersIgnoringModifiers?.lowercased().first else { return false }
            if let tool = BoardTool.allCases.first(where: { $0.shortcut == character }) {
                withAnimation(Motion.select) { vm.tool = tool }
                return true
            }
            switch character {
            case "=", "+": canvas.zoomIn(aroundPointer: true)
            case "-": canvas.zoomOut(aroundPointer: true)
            case "0": canvas.fit(vm.contentBounds)
            case "1": canvas.zoom(to: 1, aroundPointer: true)
            default: return false
            }
            return true
        }
    }

    /// Screen-space drag: pans, draws (pen) or pulls out an arrow.
    private var canvasDrag: some Gesture {
        DragGesture(minimumDistance: vm.tool == .pen ? 1 : 3)
            .onChanged { value in
                switch vm.tool {
                case .pen:
                    if vm.liveStroke.isEmpty { vm.continueStroke(to: canvas.toBoard(value.startLocation)) }
                    vm.continueStroke(to: canvas.toBoard(value.location))
                case .arrow:
                    vm.dragArrow(from: canvas.toBoard(value.startLocation), to: canvas.toBoard(value.location))
                default:
                    if panStart == nil { panStart = canvas.pan }
                    if let start = panStart {
                        canvas.setPan(CGSize(
                            width: start.width + value.translation.width,
                            height: start.height + value.translation.height
                        ))
                    }
                }
            }
            .onEnded { _ in
                panStart = nil
                switch vm.tool {
                case .pen: vm.endStroke()
                case .arrow: vm.endArrow()
                default: break
                }
            }
    }

    // MARK: Content

    private func boardContent(_ board: Board) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(board.clusters) { cluster in
                ClusterFrameView(
                    cluster: cluster,
                    theme: theme,
                    isSelected: vm.selection == .frame(cluster.id),
                    isInteractive: vm.tool == .select,
                    liveOffset: vm.dragOffset(frame: cluster.id),
                    onSelect: { vm.selection = .frame(cluster.id) },
                    onDrag: { vm.dragFrame(cluster, by: $0) },
                    onMove: { vm.endFrameDrag(cluster, by: $0) },
                    onResize: { vm.resizeFrame(cluster, by: $0) },
                    onRename: {
                        app.ask("Rename frame", placeholder: "Frame title", text: cluster.title) { vm.renameFrame(cluster.id, to: $0) }
                    },
                    onDelete: { vm.deleteFrame(cluster.id) }
                )
                .offset(x: cluster.origin.x, y: cluster.origin.y)
            }

            ForEach(board.allStrokes) { stroke in
                StrokeView(
                    stroke: stroke,
                    isSelected: vm.selection == .stroke(stroke.id),
                    theme: theme,
                    onSelect: { vm.selection = .stroke(stroke.id) },
                    onMove: { vm.moveStroke(stroke.id, by: $0) },
                    onDelete: { vm.deleteStroke(stroke.id) }
                )
                .offset(vm.dragOffset(stroke: stroke.id))
            }

            if vm.liveStroke.count > 1 {
                Path { path in path.addLines(vm.liveStroke) }
                    .stroke(Color(hex: vm.penColorHex), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    .frame(width: Self.canvasSize.width, height: Self.canvasSize.height, alignment: .topLeading)
                    .allowsHitTesting(false)
            }

            ForEach(board.connectors) { connector in
                let points = board.endpoints(for: connector)
                // Attached ends follow their items while a frame carries them.
                let fromRide = connector.fromItemID.map { vm.dragOffset(item: $0) } ?? .zero
                let toRide = connector.toItemID.map { vm.dragOffset(item: $0) } ?? .zero
                ConnectorView(
                    from: CGPoint(x: points.from.x + fromRide.width, y: points.from.y + fromRide.height),
                    to: CGPoint(x: points.to.x + toRide.width, y: points.to.y + toRide.height),
                    ends: connector.arrowEnds,
                    theme: theme,
                    isSelected: vm.selection == .connector(connector.id),
                    fromIsLoose: connector.fromItemID == nil,
                    toIsLoose: connector.toItemID == nil,
                    rideOffset: vm.dragOffset(connector: connector.id),
                    onSelect: { vm.selection = .connector(connector.id) },
                    onMove: { vm.moveConnector(connector.id, by: $0) },
                    onMoveEnd: { isStart, point in vm.moveConnectorEnd(connector.id, isStart: isStart, to: point) },
                    onSetEnds: { vm.setEnds($0, for: connector.id) },
                    onReverse: { vm.reverse(connector.id) },
                    onDelete: { vm.deleteConnector(connector.id) }
                )
            }

            if let live = vm.liveConnector {
                let points = board.endpoints(for: live)
                // Ring the items the arrow will attach to.
                ForEach([live.fromItemID, live.toItemID].compactMap { board.rect(of: $0) }, id: \.debugDescription) { rect in
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(theme.accent, lineWidth: 2.5)
                        .frame(width: rect.width + 10, height: rect.height + 10)
                        .offset(x: rect.minX - 5, y: rect.minY - 5)
                        .allowsHitTesting(false)
                        .zIndex(15)
                }
                ConnectorView(from: points.from, to: points.to, ends: live.arrowEnds, theme: theme, isSelected: true)
                    .allowsHitTesting(false)
                    .zIndex(15)
            }

            ForEach(board.items) { item in
                let ride = vm.dragOffset(item: item.id)
                itemView(item)
                    .offset(x: item.position.x + ride.width, y: item.position.y + ride.height)
                    .zIndex(vm.selectedItemID == item.id ? 10 : 1)
            }

            ForEach(board.comments) { comment in
                CommentPin(
                    comment: comment,
                    theme: theme,
                    isOpen: Binding(
                        get: { vm.openCommentID == comment.id },
                        set: { vm.openCommentID = $0 ? comment.id : nil }
                    ),
                    onMove: { vm.moveComment(comment, by: $0) },
                    onReply: { vm.reply(to: comment.id, text: $0) },
                    onResolve: { vm.toggleResolved(comment.id) },
                    onDelete: { vm.deleteComment(comment.id) }
                )
                .offset(
                    x: comment.position.x + vm.dragOffset(comment: comment.id).width,
                    y: comment.position.y + vm.dragOffset(comment: comment.id).height
                )
                .zIndex(20)
            }
        }
        .frame(width: Self.canvasSize.width, height: Self.canvasSize.height, alignment: .topLeading)
    }

    @ViewBuilder
    private func itemView(_ item: BoardItem) -> some View {
        let isSelected = vm.selectedItemID == item.id
        let isEditing = vm.editingItemID == item.id
        let isConnectorStart = vm.connectorStartID == item.id
        switch item.kind {
        case .sticky:
            StickyView(
                item: item,
                theme: theme,
                isSelected: isSelected || isConnectorStart,
                isEditing: isEditing,
                onSelect: { vm.tap(item: item) },
                onEdit: { vm.selectedItemID = item.id; vm.editingItemID = item.id },
                onEndEdit: { vm.editingItemID = nil },
                onText: { vm.setText($0, for: item) },
                onMove: { vm.move(item, by: $0) },
                onRecolor: { vm.recolor(item, to: $0) },
                onDuplicate: { vm.duplicate(item) },
                onDelete: { vm.delete(item) }
            )
        case .decision, .text:
            CanvasTextItem(
                item: item,
                theme: theme,
                isSelected: isSelected || isConnectorStart,
                isEditing: isEditing,
                onSelect: { vm.tap(item: item) },
                onEdit: { vm.selectedItemID = item.id; vm.editingItemID = item.id },
                onEndEdit: { vm.editingItemID = nil },
                onText: { vm.setText($0, for: item) },
                onMove: { vm.move(item, by: $0) },
                onDuplicate: { vm.duplicate(item) },
                onDelete: { vm.delete(item) }
            )
        }
    }

    // MARK: Chrome

    /// Beside the toolbar: sticky colours, pen colours, or arrowhead style.
    @ViewBuilder
    private var toolOptions: some View {
        VStack(spacing: 8) {
            switch vm.tool {
            case .sticky:
                ForEach(StickyColor.allCases) { color in
                    ColorSwatchButton(color: color.paper, isSelected: vm.stickyColor == color, size: 18, label: color.title) {
                        vm.stickyColor = color
                    }
                }
            case .pen:
                ForEach(["6FA8FF", "F3A7C8", "A9E5C8", "F2D98D", "EAF2FF"], id: \.self) { hex in
                    ColorSwatchButton(color: Color(hex: hex), isSelected: vm.penColorHex == hex, size: 18, label: "Pen colour") {
                        vm.penColorHex = hex
                    }
                }
            default:
                ForEach(ConnectorEnds.allCases) { ends in
                    PlainIconButton(
                        systemImage: icon(for: ends),
                        label: ends.title,
                        theme: theme,
                        size: 30,
                        isActive: vm.arrowEnds == ends
                    ) {
                        vm.arrowEnds = ends
                    }
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
        .glassPopover(theme, radius: Metric.controlRadius)
    }

    private func icon(for ends: ConnectorEnds) -> String {
        switch ends {
        case .none: "line.diagonal"
        case .end: "arrow.up.right"
        case .both: "arrow.up.left.and.arrow.down.right"
        }
    }

    @ViewBuilder
    private var toolHint: some View {
        let text: String? = switch vm.tool {
        case .select: nil
        case .sticky: "Click anywhere to add a sticky · double-click one to write"
        case .text: "Click to add text"
        case .shape: "Click to add a decision shape"
        case .pen: "Drag to draw · select a line and press Delete to remove it"
        case .arrow: "Drag to draw an arrow · start or end on an item to attach it"
        case .connector: vm.connectorStartID == nil ? "Click the first item to connect" : "Now click the item to connect it to"
        case .frame: "Click to drop a frame · drag its title to move it"
        case .comment: "Click to leave a comment"
        }
        if let text {
            HStack(spacing: 8) {
                Image(systemName: vm.tool.systemImage)
                    .font(.muse(11, weight: .medium))
                    .foregroundStyle(theme.accent)
                Text(text)
                    .font(.muse(12))
                    .foregroundStyle(theme.textSecondary)
                Text("esc")
                    .font(.muse(10.5, weight: .medium))
                    .foregroundStyle(theme.textMuted)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(theme.cardFillHover))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .glassPopover(theme, radius: 11)
            .allowsHitTesting(false)
            .transition(.opacity)
            .id(text)
        }
    }
}

// MARK: - Boards panel

/// Every board, on the right of the workspace, with New board on top.
struct BoardsPanel: View {
    @Environment(AppModel.self) private var app
    var theme: MuseTheme

    @State private var search = ""

    private var boards: [Board] {
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return app.store.recentBoards.filter { term.isEmpty || $0.title.lowercased().contains(term) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("Boards")
                    .font(.muse(15, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                CountBadge(value: app.store.boards.count, theme: theme)
                Spacer(minLength: 0)
                AccentButton(title: "New", systemImage: Icon.plus, theme: theme, height: 30, fullWidth: false, radius: 9) {
                    app.newBoard(in: app.board.board?.projectID)
                }
                .help("New board")
            }
            .padding(.horizontal, 4)

            SearchField(text: $search, placeholder: "Find a board", theme: theme, height: 34)

            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 4) {
                    let starred = boards.filter(\.isStarred)
                    if !starred.isEmpty {
                        SectionLabel(text: "Starred", theme: theme)
                            .padding(.horizontal, 6)
                            .padding(.top, 2)
                        ForEach(starred) { board in row(board) }
                    }
                    let rest = boards.filter { !$0.isStarred }
                    if !rest.isEmpty {
                        SectionLabel(text: starred.isEmpty ? "All boards" : "Others", theme: theme)
                            .padding(.horizontal, 6)
                            .padding(.top, starred.isEmpty ? 2 : 10)
                        ForEach(rest) { board in row(board) }
                    }
                    if boards.isEmpty {
                        Text(search.isEmpty ? "No boards yet." : "No boards match “\(search)”.")
                            .font(.muse(12.5))
                            .foregroundStyle(theme.textTertiary)
                            .padding(.top, 16)
                            .padding(.horizontal, 6)
                    }
                }
            }
            .scrollIndicators(.never)
        }
        .padding(.horizontal, 12)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .frame(width: 264)
        .background(theme.railFill)
        .hairline(theme, edge: .leading)
    }

    private func row(_ board: Board) -> some View {
        HoverCardRow(
            theme: theme,
            isSelected: app.board.boardID == board.id,
            radius: Metric.controlRadius,
            padding: EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 10)
        ) {
            HStack(spacing: 10) {
                MiniBoardPreview(board: board, theme: theme)
                VStack(alignment: .leading, spacing: 2) {
                    Text(board.title)
                        .font(.muse(13, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    Text("\(board.stickyCount) stickies · \(board.updatedAt.relativeShort)")
                        .font(.muse(11))
                        .foregroundStyle(theme.textTertiary)
                        .lineLimit(1)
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
}

/// A tiny tile with the board's first few sticky colours.
struct MiniBoardPreview: View {
    var board: Board
    var theme: MuseTheme

    var body: some View {
        let stickies = Array(board.items.filter { $0.kind == .sticky }.prefix(4))
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(theme.canvasFill)
            if stickies.isEmpty {
                Image(systemName: Icon.board)
                    .font(.muse(11, weight: .medium))
                    .foregroundStyle(board.accent)
            } else {
                LazyVGrid(columns: [GridItem(.fixed(11), spacing: 3), GridItem(.fixed(11), spacing: 3)], spacing: 3) {
                    ForEach(stickies) { sticky in
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(sticky.color.paper)
                            .frame(width: 11, height: 9)
                    }
                }
            }
        }
        .frame(width: 36, height: 30)
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(theme.cardStroke, lineWidth: 1))
    }
}

// MARK: - Sticky

struct StickyView: View {
    var item: BoardItem
    var theme: MuseTheme
    var isSelected: Bool
    var isEditing: Bool
    var onSelect: () -> Void
    var onEdit: () -> Void
    var onEndEdit: () -> Void
    var onText: (String) -> Void
    var onMove: (CGSize) -> Void
    var onRecolor: (StickyColor) -> Void
    var onDuplicate: () -> Void
    var onDelete: () -> Void

    @State private var drag: CGSize = .zero
    @State private var hovering = false
    @State private var draft: String = ""
    @FocusState private var editorFocused: Bool

    var body: some View {
        paper
            .overlay(alignment: .topLeading) {
                if isSelected && !isEditing {
                    controls
                        .offset(y: -40)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .offset(x: drag.width, y: drag.height)
            .onHover { value in withAnimation(Motion.hover) { hovering = value } }
            .gesture(isEditing ? nil : dragGesture)
            .onAppear { draft = item.text }
            .onChange(of: item.text) { _, value in if !isEditing { draft = value } }
            .onChange(of: isEditing) { _, editing in
                if editing { draft = item.text; editorFocused = true }
            }
            .animation(Motion.select, value: isSelected)
            .contextMenu {
                Button("Edit Text") { onEdit() }
                Button("Duplicate") { onDuplicate() }
                Menu("Colour") {
                    ForEach(StickyColor.allCases) { color in
                        Button(color.title) { onRecolor(color) }
                    }
                }
                Divider()
                Button("Delete", role: .destructive) { onDelete() }
            }
    }

    private var paper: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(item.color.paper)

            if isEditing {
                TextEditor(text: $draft)
                    .font(.muse(13, weight: .medium))
                    .foregroundStyle(item.color.ink)
                    .scrollContentBackground(.hidden)
                    .background(.clear)
                    .padding(8)
                    .focused($editorFocused)
                    .onChange(of: draft) { _, value in onText(value) }
                    .onExitCommand { onEndEdit() }
                    .onChange(of: editorFocused) { _, focused in if !focused { onEndEdit() } }
            } else {
                Text(item.text.isEmpty ? "Double-click to write" : item.text)
                    .font(.muse(13, weight: .medium))
                    .lineSpacing(2)
                    .foregroundStyle(item.color.ink.opacity(item.text.isEmpty ? 0.45 : 1))
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .frame(width: item.size.width, height: item.size.height)
        .rotationEffect(.degrees(isSelected ? 0 : item.rotation))
        .shadow(color: .black.opacity(hovering || isSelected ? 0.44 : 0.34), radius: hovering ? 14 : 10, y: hovering ? 8 : 6)
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(theme.accent, lineWidth: isSelected ? 2 : 0)
        )
        .overlay(handles.opacity(isSelected ? 1 : 0))
        .scaleEffect(hovering && !isSelected ? 1.02 : 1)
        .onTapGesture(count: 2) { onEdit() }
        .onTapGesture { onSelect() }
    }

    private var handles: some View {
        GeometryReader { proxy in
            ForEach(Array(corners(in: proxy.size).enumerated()), id: \.offset) { _, point in
                Circle()
                    .fill(.white)
                    .overlay(Circle().strokeBorder(theme.accent, lineWidth: 1.5))
                    .frame(width: 8, height: 8)
                    .position(x: point.x, y: point.y)
            }
        }
        .allowsHitTesting(false)
    }

    private func corners(in size: CGSize) -> [CGPoint] {
        [
            CGPoint(x: 0, y: 0),
            CGPoint(x: size.width, y: 0),
            CGPoint(x: 0, y: size.height),
            CGPoint(x: size.width, y: size.height)
        ]
    }

    private var controls: some View {
        HStack(spacing: 6) {
            ForEach(StickyColor.allCases) { color in
                ColorSwatchButton(
                    color: color.paper,
                    isSelected: color == item.color,
                    size: 16,
                    label: color.title
                ) { onRecolor(color) }
            }
            Rectangle().fill(theme.hairline).frame(width: 1, height: 16)
            PlainIconButton(systemImage: Icon.edit, label: "Edit text", theme: theme, size: 22, action: onEdit)
            PlainIconButton(systemImage: Icon.copy, label: "Duplicate", theme: theme, size: 22, action: onDuplicate)
            PlainIconButton(systemImage: Icon.trash, label: "Delete sticky", theme: theme, size: 22, action: onDelete)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .glassPopover(theme, radius: Metric.smallRadius)
        .fixedSize()
    }

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                drag = value.translation
                if !isSelected { onSelect() }
            }
            .onEnded { value in
                drag = .zero
                onMove(value.translation)
            }
    }
}

// MARK: - Text and decision shapes

/// A free text label or a decision shape: select, drag, double-click to edit.
struct CanvasTextItem: View {
    var item: BoardItem
    var theme: MuseTheme
    var isSelected: Bool
    var isEditing: Bool
    var onSelect: () -> Void
    var onEdit: () -> Void
    var onEndEdit: () -> Void
    var onText: (String) -> Void
    var onMove: (CGSize) -> Void
    var onDuplicate: () -> Void
    var onDelete: () -> Void

    @State private var drag: CGSize = .zero
    @State private var draft = ""
    @FocusState private var focused: Bool

    private var isDecision: Bool { item.kind == .decision }
    private var placeholder: String { isDecision ? "Decision" : "Text" }

    var body: some View {
        content
            .frame(width: item.size.width, height: item.size.height, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: isDecision ? 14 : 8, style: .continuous)
                    .fill(isDecision ? theme.accent.opacity(0.12) : .clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: isDecision ? 14 : 8, style: .continuous)
                    .strokeBorder(
                        isDecision ? theme.accent : theme.accent.opacity(isSelected ? 0.9 : 0),
                        style: StrokeStyle(lineWidth: isDecision ? 2 : 1.5, dash: isDecision || isSelected ? [] : [4, 3])
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: isDecision ? 16 : 10, style: .continuous)
                    .strokeBorder(theme.accent.opacity(isSelected && isDecision ? 0.5 : 0), lineWidth: 4)
                    .padding(-4)
            )
            .contentShape(Rectangle())
            .offset(x: drag.width, y: drag.height)
            .gesture(isEditing ? nil : dragGesture)
            .onTapGesture(count: 2) { onEdit() }
            .onTapGesture { onSelect() }
            .onAppear { draft = item.text }
            .onChange(of: isEditing) { _, editing in
                if editing { draft = item.text; focused = true }
            }
            .contextMenu {
                Button("Edit Text") { onEdit() }
                Button("Duplicate") { onDuplicate() }
                Divider()
                Button("Delete", role: .destructive) { onDelete() }
            }
    }

    @ViewBuilder
    private var content: some View {
        if isEditing {
            TextField(placeholder, text: $draft, axis: .vertical)
                .textFieldStyle(.plain)
                .font(font)
                .foregroundStyle(ink)
                .padding(.horizontal, isDecision ? 18 : 6)
                .focused($focused)
                .onChange(of: draft) { _, value in onText(value) }
                .onSubmit { onEndEdit() }
                .onExitCommand { onEndEdit() }
                .onChange(of: focused) { _, value in if !value { onEndEdit() } }
        } else {
            Text(item.text.isEmpty ? "Double-click to write" : item.text)
                .font(font)
                .lineSpacing(2)
                .foregroundStyle(item.text.isEmpty ? theme.textMuted : ink)
                .padding(.horizontal, isDecision ? 18 : 6)
        }
    }

    private var font: Font { isDecision ? .muse(14.5, weight: .semibold) : .muse(18, weight: .semibold) }
    private var ink: Color { isDecision && theme.isDark ? Color(hex: "EAF2FF") : theme.textPrimary }

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                drag = value.translation
                if !isSelected { onSelect() }
            }
            .onEnded { value in
                drag = .zero
                onMove(value.translation)
            }
    }
}

// MARK: - Frames

struct ClusterFrameView: View {
    var cluster: ClusterFrame
    var theme: MuseTheme
    var isSelected: Bool = false
    /// With the Select tool the whole frame is a handle; with other tools its
    /// body lets clicks through so stickies can be placed inside it.
    var isInteractive: Bool = true
    /// How far the frame has been dragged so far (it carries its contents).
    var liveOffset: CGSize = .zero
    var onSelect: () -> Void = {}
    var onDrag: (CGSize) -> Void = { _ in }
    var onMove: (CGSize) -> Void = { _ in }
    var onResize: (CGSize) -> Void = { _ in }
    var onRename: () -> Void = {}
    var onDelete: () -> Void = {}

    @State private var resize: CGSize = .zero

    private var moveGesture: some Gesture {
        DragGesture(minimumDistance: 3)
            .onChanged { value in onDrag(value.translation) }
            .onEnded { value in onMove(value.translation) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(cluster.title.uppercased())
                .font(.muse(12, weight: .semibold))
                .tracking(0.7)
                .foregroundStyle(cluster.tint)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(cluster.tint.opacity(isSelected ? 0.18 : 0))
                )
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { onRename() }
                .onTapGesture { onSelect() }
                .gesture(moveGesture)
                .help("Drag to move with everything inside · double-click to rename")
                .contextMenu { menu }

            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(cluster.tint.opacity(isSelected ? 0.08 : 0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            cluster.tint.opacity(isSelected ? 0.8 : 0.35),
                            style: StrokeStyle(lineWidth: isSelected ? 1.5 : 1, dash: [5, 4])
                        )
                )
                .frame(
                    width: max(140, cluster.size.width + resize.width),
                    height: max(90, cluster.size.height + resize.height)
                )
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .onTapGesture { onSelect() }
                .gesture(moveGesture)
                .contextMenu { menu }
                .allowsHitTesting(isInteractive)
                .overlay(alignment: .bottomTrailing) {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(cluster.tint)
                            .frame(width: 12, height: 12)
                            .offset(x: 4, y: 4)
                            .gesture(
                                DragGesture()
                                    .onChanged { resize = $0.translation }
                                    .onEnded { value in
                                        resize = .zero
                                        onResize(value.translation)
                                    }
                            )
                            .help("Drag to resize")
                    }
                }
        }
        .offset(x: liveOffset.width, y: liveOffset.height - 20)
    }

    @ViewBuilder
    private var menu: some View {
        Button("Rename…") { onRename() }
        Divider()
        Button("Delete Frame", role: .destructive) { onDelete() }
    }
}

// MARK: - Connectors and strokes

struct ConnectorView: View {
    var from: CGPoint
    var to: CGPoint
    var ends: ConnectorEnds = .end
    var theme: MuseTheme
    var isSelected: Bool = false
    /// Loose ends move when the arrow is dragged; attached ends stay on their items.
    var fromIsLoose: Bool = true
    var toIsLoose: Bool = true
    /// Offset while a frame carrying this arrow is dragged.
    var rideOffset: CGSize = .zero
    var onSelect: () -> Void = {}
    var onMove: (CGSize) -> Void = { _ in }
    var onMoveEnd: (_ isStart: Bool, _ point: CGPoint) -> Void = { _, _ in }
    var onSetEnds: (ConnectorEnds) -> Void = { _ in }
    var onReverse: () -> Void = {}
    var onDelete: () -> Void = {}

    @State private var drag: CGSize = .zero
    @State private var endDrag: (isStart: Bool, offset: CGSize)?

    private var start: CGPoint {
        var point = from
        if fromIsLoose {
            point.x += drag.width + rideOffset.width
            point.y += drag.height + rideOffset.height
        }
        if let endDrag, endDrag.isStart {
            point.x += endDrag.offset.width
            point.y += endDrag.offset.height
        }
        return point
    }

    private var end: CGPoint {
        var point = to
        if toIsLoose {
            point.x += drag.width + rideOffset.width
            point.y += drag.height + rideOffset.height
        }
        if let endDrag, !endDrag.isStart {
            point.x += endDrag.offset.width
            point.y += endDrag.offset.height
        }
        return point
    }

    private var line: Path {
        Path { path in
            path.move(to: start)
            path.addLine(to: end)
        }
    }

    /// Arrowheads at the ends the style asks for, pointing along the line.
    private var heads: Path {
        Path { path in
            if ends != .none { addHead(to: &path, tip: end, tail: start) }
            if ends == .both { addHead(to: &path, tip: start, tail: end) }
        }
    }

    private func addHead(to path: inout Path, tip: CGPoint, tail: CGPoint) {
        let angle = atan2(tip.y - tail.y, tip.x - tail.x)
        let length: CGFloat = 13
        let spread: CGFloat = .pi / 7
        path.move(to: CGPoint(x: tip.x - length * cos(angle - spread), y: tip.y - length * sin(angle - spread)))
        path.addLine(to: tip)
        path.addLine(to: CGPoint(x: tip.x - length * cos(angle + spread), y: tip.y - length * sin(angle + spread)))
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                if isSelected {
                    line.stroke(theme.accent.opacity(0.25), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                }
                line.stroke(theme.accent.opacity(isSelected ? 0.95 : 0.7), style: StrokeStyle(lineWidth: isSelected ? 2.5 : 2, lineCap: .round))
                heads.stroke(theme.accent.opacity(isSelected ? 0.95 : 0.8), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            .frame(width: BoardView.canvasSize.width, height: BoardView.canvasSize.height, alignment: .topLeading)
            .contentShape(line.strokedPath(StrokeStyle(lineWidth: 14, lineCap: .round)))
            .onTapGesture(perform: onSelect)
            .gesture(
                DragGesture(minimumDistance: 3)
                    .onChanged { value in
                        if !isSelected { onSelect() }
                        drag = value.translation
                    }
                    .onEnded { value in
                        drag = .zero
                        onMove(value.translation)
                    }
            )
            .contextMenu {
                ForEach(ConnectorEnds.allCases) { option in
                    Button {
                        onSetEnds(option)
                    } label: {
                        if option == ends { Label(option.title, systemImage: "checkmark") } else { Text(option.title) }
                    }
                }
                Button("Reverse Direction", action: onReverse)
                    .disabled(ends == .both)
                Divider()
                Button("Delete Arrow", role: .destructive, action: onDelete)
            }

            // End handles: drag one to re-aim or re-attach that end.
            if isSelected {
                handle(at: start, isStart: true)
                handle(at: end, isStart: false)
            }
        }
        .frame(width: BoardView.canvasSize.width, height: BoardView.canvasSize.height, alignment: .topLeading)
    }

    private func handle(at point: CGPoint, isStart: Bool) -> some View {
        Circle()
            .fill(.white)
            .overlay(Circle().strokeBorder(theme.accent, lineWidth: 2))
            .frame(width: 12, height: 12)
            .contentShape(Circle().inset(by: -6))
            .position(point)
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in endDrag = (isStart, value.translation) }
                    .onEnded { value in
                        endDrag = nil
                        let base = isStart ? start : end
                        onMoveEnd(isStart, CGPoint(x: base.x + value.translation.width, y: base.y + value.translation.height))
                    }
            )
            .help("Drag to move this end · drop it on an item to attach")
    }
}

struct StrokeView: View {
    var stroke: BoardStroke
    var isSelected: Bool
    var theme: MuseTheme
    var onSelect: () -> Void
    var onMove: (CGSize) -> Void = { _ in }
    var onDelete: () -> Void

    @State private var drag: CGSize = .zero

    private var path: Path {
        Path { $0.addLines(stroke.points) }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if isSelected {
                path.stroke(theme.accent.opacity(0.35), style: StrokeStyle(lineWidth: stroke.width + 6, lineCap: .round, lineJoin: .round))
            }
            path.stroke(stroke.color, style: StrokeStyle(lineWidth: stroke.width, lineCap: .round, lineJoin: .round))
        }
        .frame(width: BoardView.canvasSize.width, height: BoardView.canvasSize.height, alignment: .topLeading)
        .contentShape(path.strokedPath(StrokeStyle(lineWidth: max(stroke.width, 12), lineCap: .round)))
        .offset(drag)
        .onTapGesture(perform: onSelect)
        .gesture(
            DragGesture(minimumDistance: 3)
                .onChanged { value in
                    if !isSelected { onSelect() }
                    drag = value.translation
                }
                .onEnded { value in
                    drag = .zero
                    onMove(value.translation)
                }
        )
        .contextMenu {
            Button("Delete Drawing", role: .destructive, action: onDelete)
        }
    }
}

// MARK: - Comments

struct CommentPin: View {
    var comment: BoardComment
    var theme: MuseTheme
    @Binding var isOpen: Bool
    var onMove: (CGSize) -> Void = { _ in }
    var onReply: (String) -> Void = { _ in }
    var onResolve: () -> Void = {}
    var onDelete: () -> Void = {}

    @State private var hovering = false
    @State private var drag: CGSize = .zero

    private var resolved: Bool { comment.isResolved ?? false }

    var body: some View {
        HStack(spacing: 6) {
            pin
            if hovering && !isOpen {
                Text(comment.replyCount == 1 ? "1 reply" : "\(comment.replyCount) replies")
                    .font(.muse(11.5))
                    .foregroundStyle(theme.textPrimary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .glassPopover(theme, radius: 7)
                    .transition(.opacity)
            }
        }
        .offset(x: drag.width, y: drag.height)
        .onHover { value in withAnimation(Motion.hover) { hovering = value } }
        .help("\(comment.authorName) · \(comment.replyCount) replies")
    }

    private var pin: some View {
        let shape = UnevenRoundedRectangle(
            cornerRadii: RectangleCornerRadii(topLeading: 17, bottomLeading: 4, bottomTrailing: 17, topTrailing: 17),
            style: .continuous
        )
        return Group {
            if resolved {
                Image(systemName: "checkmark")
                    .font(.muse(12, weight: .bold))
            } else {
                Text(initials(comment.authorName))
                    .font(.muse(11, weight: .semibold))
            }
        }
        .foregroundStyle(.white)
        .frame(width: 34, height: 34)
        .background(shape.fill(resolved ? Color.gray : comment.authorColor))
        .overlay(shape.strokeBorder(.white.opacity(0.9), lineWidth: 2))
        .opacity(resolved ? 0.7 : 1)
        .onTapGesture { isOpen.toggle() }
        .gesture(
            DragGesture()
                .onChanged { drag = $0.translation }
                .onEnded { value in
                    drag = .zero
                    onMove(value.translation)
                }
        )
        .overlay(
            shape
                .strokeBorder(Color.white, lineWidth: isOpen ? 3 : 0)
                .padding(-3)
                .allowsHitTesting(false)
        )
        .contextMenu {
            Button(isOpen ? "Close Thread" : "Open Thread") { isOpen.toggle() }
            Button(resolved ? "Reopen" : "Resolve", action: onResolve)
            Divider()
            Button("Delete Comment", role: .destructive, action: onDelete)
        }
    }

    private func initials(_ name: String) -> String {
        name.split(separator: " ").compactMap(\.first).prefix(2).map(String.init).joined().uppercased()
    }
}

struct CommentThreadView: View {
    var comment: BoardComment
    var theme: MuseTheme
    var onReply: (String) -> Void
    var onResolve: () -> Void
    var onDelete: () -> Void
    var onClose: () -> Void = {}

    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Avatar(initials: initials(comment.authorName), color: comment.authorColor, size: 22)
                Text(comment.authorName)
                    .font(.muse(13, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Spacer(minLength: 0)
                PlainIconButton(
                    systemImage: (comment.isResolved ?? false) ? "arrow.uturn.backward" : "checkmark.circle",
                    label: (comment.isResolved ?? false) ? "Reopen" : "Resolve",
                    theme: theme,
                    size: 24,
                    action: onResolve
                )
                PlainIconButton(systemImage: Icon.trash, label: "Delete comment", theme: theme, size: 24, action: onDelete)
                PlainIconButton(systemImage: Icon.close, label: "Close", theme: theme, size: 24, action: onClose)
            }

            if comment.earlierReplyCount > 0 {
                Text("\(comment.earlierReplyCount) earlier \(comment.earlierReplyCount == 1 ? "reply" : "replies")")
                    .font(.muse(11.5))
                    .foregroundStyle(theme.textMuted)
            }

            if comment.thread.isEmpty && comment.earlierReplyCount == 0 {
                Text("Start the thread — what should people know here?")
                    .font(.muse(12))
                    .foregroundStyle(theme.textTertiary)
            }

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(comment.thread) { reply in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(reply.authorName)
                                    .font(.muse(12, weight: .semibold))
                                    .foregroundStyle(theme.textPrimary)
                                Text(reply.createdAt.relativeShort)
                                    .font(.muse(11))
                                    .foregroundStyle(theme.textMuted)
                            }
                            Text(reply.text)
                                .font(.muse(12.5))
                                .foregroundStyle(theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 220)
            .fixedSize(horizontal: false, vertical: comment.thread.count < 4)

            HStack(spacing: 8) {
                TextField("Reply…", text: $draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.muse(13))
                    .lineLimit(1...4)
                    .focused($focused)
                    .onSubmit(send)
                Button(action: send) {
                    Image(systemName: Icon.send)
                        .font(.muse(11, weight: .bold))
                        .foregroundStyle(theme.onAccent)
                        .frame(width: 26, height: 26)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.accent))
                }
                .buttonStyle(.plain)
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Send reply")
            }
            .padding(.leading, 10)
            .padding(.trailing, 5)
            .padding(.vertical, 5)
            .glassField(theme, radius: 10, focused: focused)
        }
        .padding(14)
        .frame(width: 300)
        .onAppear { focused = true }
        .onExitCommand(perform: onClose)
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        onReply(text)
        draft = ""
    }

    private func initials(_ name: String) -> String {
        name.split(separator: " ").compactMap(\.first).prefix(2).map(String.init).joined().uppercased()
    }
}

// MARK: - Chrome

struct BoardToolbar: View {
    var theme: MuseTheme
    var tool: BoardTool
    var onPick: (BoardTool) -> Void

    var body: some View {
        VStack(spacing: 4) {
            ForEach(BoardTool.allCases) { item in
                PlainIconButton(
                    systemImage: item.systemImage,
                    label: item.shortcut.map { "\(item.title) (\(String($0).uppercased()))" } ?? item.title,
                    theme: theme,
                    size: Metric.toolSize,
                    isActive: item == tool
                ) { onPick(item) }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
        .glassPopover(theme)
    }
}

struct ZoomControl: View {
    var theme: MuseTheme
    var label: String
    var onOut: () -> Void
    var onIn: () -> Void
    var onFit: () -> Void
    var onActual: () -> Void = {}

    var body: some View {
        HStack(spacing: 2) {
            PlainIconButton(systemImage: Icon.minus, label: "Zoom out (-)", theme: theme, size: 30, action: onOut)
            Button(action: onActual) {
                Text(label)
                    .font(.muse(12.5, weight: .medium))
                    .foregroundStyle(theme.textPrimary.opacity(0.9))
                    .monospacedDigit()
                    .frame(minWidth: 44)
            }
            .buttonStyle(.plain)
            .help("Actual size (1) · pinch or ⌘-scroll to zoom")
            PlainIconButton(systemImage: Icon.plus, label: "Zoom in (+)", theme: theme, size: 30, action: onIn)
            Rectangle().fill(theme.hairline).frame(width: 1, height: 18).padding(.horizontal, 4)
            Button("Fit", action: onFit)
                .buttonStyle(.plain)
                .font(.muse(12.5))
                .foregroundStyle(theme.textSecondary)
                .padding(.horizontal, 8)
                .help("Fit everything (0)")
        }
        .padding(4)
        .glassPopover(theme, radius: Metric.controlRadius)
        .padding(.bottom, 20)
    }
}

struct MusePanel: View {
    var summary: BoardSummary?
    var theme: MuseTheme
    var isExpanded: Bool
    var isWorking: Bool
    var onToggle: () -> Void
    var onWriteNote: () -> Void
    var onGroup: () -> Void
    var onReread: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                BrandMark(theme: theme, size: 26)
                Text(isWorking ? "Muse is reading the board…" : "Muse read the board")
                    .font(.muse(13, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Spacer(minLength: 0)
                if isWorking {
                    ProgressView()
                        .controlSize(.small)
                } else if summary != nil {
                    PlainIconButton(systemImage: Icon.retry, label: "Read it again", theme: theme, size: 24, action: onReread)
                }
                PlainIconButton(
                    systemImage: isExpanded ? Icon.chevronDown : "chevron.up",
                    label: isExpanded ? "Hide panel" : "Show panel",
                    theme: theme,
                    size: 24,
                    action: onToggle
                )
            }

            if isExpanded, let summary {
                Text(summary.headline)
                    .font(.muse(13))
                    .lineSpacing(3)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                FlowChips(items: summary.themes, theme: theme)

                HStack(spacing: 8) {
                    AccentButton(
                        title: "Write it to a note",
                        systemImage: Icon.notes,
                        theme: theme,
                        height: 36,
                        fullWidth: true,
                        radius: 11,
                        action: onWriteNote
                    )
                    SoftButton(title: "Group on board", theme: theme, height: 36, action: onGroup)
                }
                .disabled(isWorking)
            }
        }
        .padding(16)
        .frame(width: 340, alignment: .leading)
        .glassPopover(theme, radius: 20)
    }
}

/// Theme chips that wrap onto a second line instead of overflowing.
struct FlowChips: View {
    var items: [String]
    var theme: MuseTheme

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(items)
            VStack(alignment: .leading, spacing: 6) {
                row(Array(items.prefix((items.count + 1) / 2)))
                row(Array(items.dropFirst((items.count + 1) / 2)))
            }
        }
    }

    private func row(_ values: [String]) -> some View {
        HStack(spacing: 6) {
            ForEach(values, id: \.self) { item in
                Text(item)
                    .font(.muse(11.5))
                    .foregroundStyle(theme.isDark ? Color(hex: "C8DEFF") : theme.accent)
                    .lineLimit(1)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule(style: .continuous).fill(theme.accentWash))
                    .overlay(Capsule(style: .continuous).strokeBorder(theme.accentEdge, lineWidth: 1))
            }
        }
    }
}
