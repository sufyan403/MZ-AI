//
//  AssistantService.swift
//  MZ-AI-Workspace
//
//  The assistant is behind a protocol so a real backend can replace the
//  local responder without touching a view or a view model.
//

import Foundation

struct AssistantReply {
    var toolRun: ToolRun?
    var text: String
    var sources: [SourceRef] = []
}

/// The models offered by the picker in every header.
enum AssistantModel: String, CaseIterable, Identifiable, Codable {
    case pro = "Muse 2 Pro"
    case standard = "Muse 2"
    case mini = "Muse Mini"

    var id: String { rawValue }
    var title: String { rawValue }

    var blurb: String {
        switch self {
        case .pro: "Best for long documents and boards"
        case .standard: "Balanced speed and depth"
        case .mini: "Fastest, for quick questions"
        }
    }
}

/// Everything a backend needs for one turn. A real HTTP client receives
/// exactly this — the history carries each message's attachments.
struct AssistantRequest {
    var prompt: String
    var history: [Message]
    var instructions: String?
    var model: AssistantModel
    var attachments: [Attachment] = []
}

protocol AssistantService {
    /// Text as it arrives, so the UI can stream like the design shows.
    /// Throws when the request fails.
    func stream(_ request: AssistantRequest) -> AsyncThrowingStream<String, Error>
    /// The non-text parts of a reply, known up front.
    func envelope(for request: AssistantRequest) -> AssistantReply
}


/// A local stand-in: no network, deterministic. Used for previews and
/// tests; the app talks to `FirebaseAssistantService`.
struct LocalAssistantService: AssistantService {

    var typingSpeed: Duration = .milliseconds(14)

    func envelope(for request: AssistantRequest) -> AssistantReply {
        Self.answer(for: request)
    }

    func stream(_ request: AssistantRequest) -> AsyncThrowingStream<String, Error> {
        let words = Self.answer(for: request).text.split(separator: " ", omittingEmptySubsequences: false)
        let speed: Duration = request.model == .mini ? .milliseconds(7) : typingSpeed

        return AsyncThrowingStream { continuation in
            let task = Task {
                for (index, word) in words.enumerated() {
                    if Task.isCancelled { break }
                    try? await Task.sleep(for: speed)
                    continuation.yield(index == 0 ? String(word) : " " + String(word))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: - Canned answers

    private static func answer(for request: AssistantRequest) -> AssistantReply {
        if !request.attachments.isEmpty {
            return attachmentAnswer(request.attachments)
        }
        return answer(for: request.prompt)
    }

    /// A local, extractive read of attached files: size, then the opening
    /// sentences of each. A real model replaces this with an actual summary.
    private static func attachmentAnswer(_ attachments: [Attachment]) -> AssistantReply {
        var parts: [String] = []
        var sources: [SourceRef] = []
        for attachment in attachments {
            if let text = attachment.textContent, !text.isEmpty {
                let words = text.split { $0.isWhitespace || $0.isNewline }.count
                let sentences = text
                    .replacingOccurrences(of: "\n", with: " ")
                    .split(whereSeparator: { ".!?".contains($0) })
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { $0.count > 20 }
                    .prefix(3)
                let opening = sentences.isEmpty ? "It's short — nothing much to pull out." : sentences.map { "• \($0)." }.joined(separator: "\n")
                parts.append("**\(attachment.name)** — about \(words) words. It opens with:\n\(opening)")
                sources.append(SourceRef(title: attachment.name, detail: "\(words) words"))
            } else {
                parts.append("**\(attachment.name)** (\(attachment.sizeLabel)) is attached. I can't read \(attachment.kind == .image ? "images" : "this file type") offline — it goes to the model once the API is connected.")
                sources.append(SourceRef(title: attachment.name, detail: attachment.sizeLabel))
            }
        }
        return AssistantReply(
            toolRun: ToolRun(
                summary: "Read \(attachments.count) attached file\(attachments.count == 1 ? "" : "s")",
                detail: attachments.map(\.name).joined(separator: ", "),
                duration: 0.6,
                systemImage: Icon.attach
            ),
            text: parts.joined(separator: "\n\n"),
            sources: sources
        )
    }

    private static func answer(for prompt: String) -> AssistantReply {
        let text = prompt.lowercased()

        if text.contains("board") && (text.contains("summar") || text.contains("cluster") || text.contains("theme")) {
            return AssistantReply(
                toolRun: ToolRun(summary: "Read 18 stickies from Q4 planning", duration: 1.1, systemImage: Icon.board),
                text: """
                Four themes, and two of them are what put the December date at risk.

                1. Retries — failures stay invisible until a customer writes in.
                2. Visibility — support has no timeline of what the system tried.
                3. Ownership — dunning emails have no owner, so they drift.
                4. Self-serve — nothing lets a customer fix their own card.

                Retries and visibility are the ones to scope now; self-serve can follow.
                """,
                sources: [SourceRef(title: "Q4 planning", detail: "Board · 18 stickies, 4 themes")]
            )
        }

        if text.contains("note") {
            return AssistantReply(
                text: """
                Written up as a note with the four themes, the decision, and three next steps — \
                the first one already ticked off. It's in Notes, and linked back to the board it came from.
                """
            )
        }

        if text.contains("postgres") || text.contains("migrat") || text.contains("cutover") {
            return AssistantReply(
                toolRun: ToolRun(summary: "Read 3 files from the project", duration: 2.4, systemImage: Icon.file),
                text: """
                Dual-write, then read-switch. It's the only route here that keeps a rollback cheap \
                after you've started taking real traffic.

                1. Backfill, then dual-write for a week and diff the two ledgers nightly.
                2. Move reads behind a flag, one tenant at a time.
                3. Keep the old database writable for 14 days — that's your rollback window.

                If the diff is clean for seven nights, flip the remaining tenants in one go.
                """,
                sources: [SourceRef(title: "billing-migration-plan.md", detail: "sections 2 and 5")]
            )
        }

        if text.contains("retro") {
            return AssistantReply(
                text: """
                Drafted a retro board with four columns — kept, dropped, puzzles, and the one change \
                worth making next sprint. Open it from Workspace and the stickies are ready to fill in.
                """
            )
        }

        return AssistantReply(
            text: """
            Here's what I'd do. Start from what you already have in this workspace: the board holds the \
            raw thinking, the notes hold what you decided, and this thread can turn either one into the other.

            Tell me which of those three you want to work from and I'll take it further — I can tighten a note, \
            group a board into themes, or pull the open questions into a checklist.
            """
        )
    }
}
