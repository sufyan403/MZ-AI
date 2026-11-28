//
//  Board.swift
//  MZ-AI-Workspace
//

import SwiftUI

/// Sticky paper colours — unchanged between light and dark mode.
enum StickyColor: String, Codable, CaseIterable, Identifiable {
    case sand, blue, pink, mint

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sand: "Yellow"
        case .blue: "Blue"
        case .pink: "Pink"
        case .mint: "Mint"
        }
    }

    var paperHex: String {
        switch self {
        case .sand: "F2D98D"
        case .blue: "9CC6FF"
        case .pink: "F3A7C8"
        case .mint: "A9E5C8"
        }
    }

    var inkHex: String {
        switch self {
        case .sand: "2A2208"
        case .blue: "0B2142"
        case .pink: "3A1326"
        case .mint: "0C2C22"
        }
    }

    var paper: Color { Color(hex: paperHex) }
    var ink: Color { Color(hex: inkHex) }
}

/// What the board holds. Stickies, a decision shape, cluster frames, comment pins.
enum BoardItemKind: String, Codable {
    case sticky, decision, text
}

struct BoardItem: Identifiable, Hashable, Codable {
    var id: UUID = UUID()
    var kind: BoardItemKind = .sticky
    var text: String
    var color: StickyColor = .sand
    var position: CGPoint
    var rotation: Double = 0
    var size: CGSize = CGSize(width: Metric.stickyWidth, height: Metric.stickyHeight)
    /// Name of the cluster this item was grouped into.
    var cluster: String?
}

/// The dashed cluster frame Muse draws around a theme.
struct ClusterFrame: Identifiable, Hashable, Codable {
    var id: UUID = UUID()
    var title: String
    var origin: CGPoint
    var size: CGSize
    var tintHex: String
    /// True for frames the user drew; Muse's theme clusters leave it nil.
    var isUserFrame: Bool?

    var tint: Color { Color(hex: tintHex) }
}

struct CommentReply: Identifiable, Hashable, Codable {
    var id: UUID = UUID()
    var authorName: String
    var text: String
    var createdAt: Date = .now
}

struct BoardComment: Identifiable, Hashable, Codable {
    var id: UUID = UUID()
    var authorName: String
    var authorColorHex: String
    var position: CGPoint
    var replyCount: Int
    /// The thread. Older sample pins only carry a count.
    var replies: [CommentReply]?
    var isResolved: Bool?

    var thread: [CommentReply] { replies ?? [] }
    /// Replies that exist only as a count (from before threads were stored).
    var earlierReplyCount: Int { max(replyCount - thread.count, 0) }

    var authorColor: Color { Color(hex: authorColorHex) }

    var initials: String {
        authorName.split(separator: " ").compactMap(\.first).prefix(2).map(String.init).joined().uppercased()
    }
}

struct BoardConnector: Identifiable, Hashable, Codable {
    var id: UUID = UUID()
    var from: CGPoint
    var to: CGPoint
    /// When set, the connector follows these items as they move.
    var fromItemID: UUID?
    var toItemID: UUID?
    /// Which ends carry an arrowhead. nil reads as `.end` (older boards).
    var ends: ConnectorEnds?

    var arrowEnds: ConnectorEnds { ends ?? .end }
}

enum ConnectorEnds: String, Codable, CaseIterable, Identifiable {
    case none, end, both

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "Plain line"
        case .end: "Arrow at end"
        case .both: "Arrows at both ends"
        }
    }
}

/// A freehand line drawn with the pen tool.
struct BoardStroke: Identifiable, Hashable, Codable {
    var id: UUID = UUID()
    var points: [CGPoint]
    var colorHex: String = "6FA8FF"
    var width: Double = 3

    var color: Color { Color(hex: colorHex) }
}

/// The board toolbar, left edge of the canvas.
enum BoardTool: String, CaseIterable, Identifiable {
    case select, sticky, text, shape, pen, arrow, connector, frame, comment

    var id: String { rawValue }

    var title: String {
        switch self {
        case .select: "Select"
        case .sticky: "Sticky note"
        case .text: "Text"
        case .shape: "Shape"
        case .pen: "Draw"
        case .arrow: "Arrow"
        case .connector: "Connector"
        case .frame: "Frame"
        case .comment: "Comment"
        }
    }

    var systemImage: String {
        switch self {
        case .select: Icon.toolSelect
        case .sticky: Icon.toolSticky
        case .text: Icon.toolText
        case .shape: Icon.toolShape
        case .pen: Icon.toolPen
        case .arrow: Icon.toolArrow
        case .connector: Icon.toolConnector
        case .frame: Icon.toolFrame
        case .comment: Icon.toolComment
        }
    }

    var shortcut: Character? {
        switch self {
        case .select: "v"
        case .sticky: "s"
        case .text: "t"
        case .shape: "r"
        case .pen: "p"
        case .arrow: "a"
        case .connector: "c"
        case .frame: "f"
        case .comment: "m"
        }
    }
}

/// What Muse found when it read the board.
struct BoardSummary: Hashable, Codable {
    var headline: String
    var themes: [String]
}

struct Board: Identifiable, Hashable, Codable {
    var id: UUID = UUID()
    var title: String
    var projectID: UUID?
    var items: [BoardItem] = []
    var clusters: [ClusterFrame] = []
    var connectors: [BoardConnector] = []
    var comments: [BoardComment] = []
    /// Pen strokes. Optional so older workspaces still decode.
    var strokes: [BoardStroke]?
    var collaborators: [Collaborator] = []
    var summary: BoardSummary?
    var accentHex: String = "9CC6FF"
    var isStarred: Bool = false
    var updatedAt: Date = .now

    var accent: Color { Color(hex: accentHex) }
    var stickyCount: Int { items.filter { $0.kind == .sticky }.count }
    var allStrokes: [BoardStroke] { strokes ?? [] }

    /// Centre of an item in board coordinates — where connectors aim.
    func center(of itemID: UUID?) -> CGPoint? {
        rect(of: itemID).map { CGPoint(x: $0.midX, y: $0.midY) }
    }

    func rect(of itemID: UUID?) -> CGRect? {
        guard let itemID, let item = items.first(where: { $0.id == itemID }) else { return nil }
        return CGRect(origin: item.position, size: item.size)
    }

    /// Where a connector is drawn: an attached end stops just outside its
    /// item's edge, on the line between the two ends, so the arrowhead shows.
    func endpoints(for connector: BoardConnector) -> (from: CGPoint, to: CGPoint) {
        let fromRect = rect(of: connector.fromItemID)
        let toRect = rect(of: connector.toItemID)
        let fromAim = fromRect.map { CGPoint(x: $0.midX, y: $0.midY) } ?? connector.from
        let toAim = toRect.map { CGPoint(x: $0.midX, y: $0.midY) } ?? connector.to
        let start = fromRect.map { Self.edgePoint(of: $0, toward: toAim) } ?? connector.from
        let end = toRect.map { Self.edgePoint(of: $0, toward: fromAim) } ?? connector.to
        return (start, end)
    }

    /// The point where a ray from the rect's centre toward `target` leaves the
    /// rect, nudged a few points outward.
    static func edgePoint(of rect: CGRect, toward target: CGPoint, gap: CGFloat = 6) -> CGPoint {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let dx = target.x - center.x, dy = target.y - center.y
        guard abs(dx) > 0.001 || abs(dy) > 0.001 else { return center }
        let tx = abs(dx) > 0.001 ? (rect.width / 2) / abs(dx) : .infinity
        let ty = abs(dy) > 0.001 ? (rect.height / 2) / abs(dy) : .infinity
        let t = min(tx, ty)
        let length = hypot(dx, dy)
        return CGPoint(
            x: center.x + dx * t + dx / length * gap,
            y: center.y + dy * t + dy / length * gap
        )
    }
}
