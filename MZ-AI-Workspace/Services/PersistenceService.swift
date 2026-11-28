//
//  PersistenceService.swift
//  MZ-AI-Workspace
//
//  The workspace is written as one JSON document in Application Support,
//  saved on a debounce so typing never blocks on disk.
//

import Foundation
import AppKit
import os

struct WorkspaceSnapshot: Codable {
    var projects: [Project] = []
    var chats: [Chat] = []
    var notes: [Note] = []
    var boards: [Board] = []
    var savedAt: Date = .now
}

@MainActor
final class PersistenceService {

    private let fileURL: URL
    private let log = Logger(subsystem: "co.mz.ai.workspace", category: "persistence")

    init(filename: String = "workspace.json") {
        let base = (try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? URL.temporaryDirectory

        let folder = base.appendingPathComponent("MZ-AI-Workspace", isDirectory: true)
        if !FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        fileURL = folder.appendingPathComponent(filename)
    }

    var storeLocation: String { fileURL.path(percentEncoded: false) }

    func load() -> WorkspaceSnapshot? {
        guard FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) else { return nil }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(WorkspaceSnapshot.self, from: data)
        } catch {
            log.error("Could not read the workspace: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    @discardableResult
    func save(_ snapshot: WorkspaceSnapshot) -> Bool {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(snapshot)
            // Atomic: a crash mid-write can never leave a half-written workspace.
            try data.write(to: fileURL, options: .atomic)
            return true
        } catch {
            log.error("Could not save the workspace: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    func revealInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([fileURL])
    }
}
