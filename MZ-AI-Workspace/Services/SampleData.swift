//
//  SampleData.swift
//  MZ-AI-Workspace
//
//  First-run content from the design: the Billing rewrite project, the
//  Q4 planning board Muse has already read and the one note it produced.
//  No sample chats — the chat list starts empty.
//

import Foundation
import CoreGraphics

enum SampleData {

    static func snapshot() -> WorkspaceSnapshot {
        let billing = Project(
            name: "Billing rewrite",
            blurb: "Everything about moving billing off MySQL — the cutover plan, the Q4 board, and the clauses we owe legal an answer on.",
            color: .blue,
            instructions: "Assume Postgres 16 and our retry queue. Prefer reversible steps, name the rollback, and flag anything that touches invoices customers have already seen.",
            access: .team,
            isPinned: true,
            members: [Collaborator(name: "You", colorHex: "333B4D", role: .owner)],
            knowledgeFiles: ["billing-migration-plan.md", "vendor-contract.pdf", "ledger-schema.sql"],
            updatedAt: .now.addingTimeInterval(-600)
        )

        let projects = [
            billing,
            Project(name: "Website copy", blurb: "Landing page, pricing page and the welcome email sequence.", color: .blue, access: .team, updatedAt: .now.addingTimeInterval(-7_200)),
            Project(name: "Hiring loop", blurb: "Interview questions, scorecards and the take-home brief.", color: .sand, updatedAt: .now.addingTimeInterval(-86_400)),
            Project(name: "Support playbook", blurb: "Macros, escalation paths and the refund policy rewrite.", color: .pink, access: .team, updatedAt: .now.addingTimeInterval(-172_800)),
            Project(name: "Mobile beta", blurb: "Crash triage, TestFlight notes and the week-one feedback dump.", color: .mint, updatedAt: .now.addingTimeInterval(-345_600)),
            Project(name: "Retro — October", blurb: "What slowed us down, and the two things we changed after.", color: .cyan, updatedAt: .now.addingTimeInterval(-604_800)),
            Project(name: "Pricing research", blurb: "Competitor tiers, willingness-to-pay notes and open questions.", color: .cyan, access: .team, updatedAt: .now.addingTimeInterval(-1_209_600))
        ]

        let q4 = q4Board(projectID: billing.id)

        let boards = [
            q4,
            Board(
                title: "Onboarding flow map",
                items: [
                    BoardItem(kind: .text, text: "Signup → verify → first board", position: CGPoint(x: 120, y: 80), size: CGSize(width: 360, height: 44)),
                    BoardItem(text: "Where do people stall?", color: .sand, position: CGPoint(x: 160, y: 170), rotation: -2)
                ],
                accentHex: "F2D98D",
                updatedAt: .now.addingTimeInterval(-26_000)
            ),
            Board(
                title: "Retro — October",
                items: [
                    BoardItem(text: "Review queues slowed everything", color: .pink, position: CGPoint(x: 180, y: 160), rotation: -3),
                    BoardItem(text: "Flaky staging database", color: .mint, position: CGPoint(x: 380, y: 120), rotation: 2)
                ],
                accentHex: "F3A7C8",
                updatedAt: .now.addingTimeInterval(-950_000)
            )
        ]

        return WorkspaceSnapshot(
            projects: projects,
            chats: [],
            notes: sampleNotes(projectID: billing.id),
            boards: boards
        )
    }

    // MARK: - The Q4 board Muse has read

    private static func q4Board(projectID: UUID) -> Board {
        let invoices = BoardItem(text: "Invoices fail silently when a card expires", color: .sand, position: CGPoint(x: 160, y: 84), rotation: -3, cluster: "Problems")
        let support = BoardItem(text: "Support can't see why a charge was retried", color: .pink, position: CGPoint(x: 372, y: 92), rotation: 2, cluster: "Problems")
        let dunning = BoardItem(text: "Nobody owns dunning emails", color: .sand, position: CGPoint(x: 262, y: 222), rotation: -1.5, cluster: "Problems")
        let queue = BoardItem(text: "Rebuild retries on a queue we can inspect", color: .blue, position: CGPoint(x: 670, y: 100), rotation: 2, cluster: "Bets")
        let timeline = BoardItem(text: "One billing timeline per customer", color: .mint, position: CGPoint(x: 870, y: 96), rotation: -2, cluster: "Bets")
        let selfServe = BoardItem(text: "Add a self-serve card update link", color: .blue, position: CGPoint(x: 770, y: 186), rotation: 1, cluster: "Bets")
        let decision = BoardItem(
            kind: .decision,
            text: "Ship billing v2 behind a flag by Dec 12",
            position: CGPoint(x: 430, y: 430),
            size: CGSize(width: 340, height: 72)
        )

        return Board(
            title: "Q4 planning",
            projectID: projectID,
            items: [invoices, support, dunning, queue, timeline, selfServe, decision],
            clusters: [
                ClusterFrame(title: "Problems", origin: CGPoint(x: 140, y: 56), size: CGSize(width: 430, height: 300), tintHex: "9BC4FF"),
                ClusterFrame(title: "Bets", origin: CGPoint(x: 650, y: 76), size: CGSize(width: 400, height: 236), tintHex: "9BE8C8")
            ],
            connectors: [
                BoardConnector(from: .zero, to: .zero, fromItemID: dunning.id, toItemID: decision.id),
                BoardConnector(from: .zero, to: .zero, fromItemID: selfServe.id, toItemID: decision.id)
            ],
            summary: BoardSummary(
                headline: "18 stickies fall into four themes. Retries and visibility are the two that block the December date.",
                themes: ["Retries", "Visibility", "Ownership", "Self-serve"]
            ),
            accentHex: "9CC6FF",
            updatedAt: .now.addingTimeInterval(-300)
        )
    }

    // MARK: - Notes

    private static func sampleNotes(projectID: UUID) -> [Note] {
        var themes = Note(
            title: "Q4 themes, written up",
            snippet: "Retries, visibility, ownership, self-serve — and the December date.",
            body: """
            The four themes

            1. Retries — failures are invisible until a customer writes in.
            2. Visibility — support has no timeline of what the system tried.
            3. Ownership — dunning emails have no owner, so they drift.
            4. Self-serve — nothing lets a customer fix their own card.
            """,
            decision: "Ship billing v2 behind a flag by Dec 12, with retries and the customer timeline in scope and self-serve card updates after.",
            tasks: [
                NoteTask(text: "Cluster the stickies and name the themes", isDone: true),
                NoteTask(text: "Write the retry queue spec", owner: "Sana", due: "Thursday"),
                NoteTask(text: "Confirm the Dec 12 date with support", owner: "Tariq")
            ],
            tags: ["billing"],
            origin: .board,
            sourceTitle: "Q4 planning board",
            colorHex: "6FA8FF",
            projectID: projectID,
            updatedAt: .now.addingTimeInterval(-900)
        )
        themes.tags = ["billing"]

        return [themes]
    }
}
