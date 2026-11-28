//
//  FileService.swift
//  MZ-AI-Workspace
//
//  Everything that touches files the user picks: open panels, copying
//  attachments and project knowledge into the container, exporting text
//  through a save panel, and opening / revealing stored files.
//

import AppKit
import UniformTypeIdentifiers
import os

@MainActor
enum FileService {

    private static let log = Logger(subsystem: "co.mz.ai.workspace", category: "files")

    /// Text pulled from a file is capped so one paste can't swamp a prompt.
    static let textLimit = 60_000

    // MARK: - Folders

    static var rootFolder: URL {
        let base = (try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? URL.temporaryDirectory
        return base.appendingPathComponent("MZ-AI-Workspace", isDirectory: true)
    }

    private static func folder(_ components: String...) -> URL {
        var url = rootFolder
        for component in components { url.appendPathComponent(component, isDirectory: true) }
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static var attachmentsFolder: URL { folder("Attachments") }

    static func knowledgeFolder(for projectID: UUID) -> URL {
        folder("Knowledge", projectID.uuidString)
    }

    // MARK: - Picking

    /// Shows an open panel. Returns the chosen files, or [] on cancel.
    static func pickFiles(
        title: String,
        types: [UTType]? = nil,
        allowsMultiple: Bool = true
    ) -> [URL] {
        let panel = NSOpenPanel()
        panel.title = title
        panel.prompt = "Add"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = allowsMultiple
        if let types { panel.allowedContentTypes = types }
        return panel.runModal() == .OK ? panel.urls : []
    }

    // MARK: - Attachments

    static func kind(of url: URL) -> Attachment.Kind {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return .other }
        if type.conforms(to: .image) { return .image }
        if type.conforms(to: .pdf) { return .pdf }
        if type.conforms(to: .text) || type.conforms(to: .sourceCode) || type.conforms(to: .json) { return .text }
        return .other
    }

    /// Copies a picked or dropped file into the container and reads its text.
    static func importAttachment(from url: URL) -> Attachment? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let id = UUID()
        let destination = attachmentsFolder.appendingPathComponent("\(id.uuidString)-\(url.lastPathComponent)")
        do {
            try FileManager.default.copyItem(at: url, to: destination)
        } catch {
            log.error("Attach failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }

        let kind = kind(of: url)
        let size = (try? FileManager.default.attributesOfItem(atPath: destination.path)[.size] as? Int) ?? 0
        var text: String?
        if kind == .text, let raw = try? String(contentsOf: destination, encoding: .utf8) {
            text = String(raw.prefix(textLimit))
        } else if kind == .pdf, let document = PDFText.extract(from: destination) {
            text = String(document.prefix(textLimit))
        }

        return Attachment(
            id: id,
            name: url.lastPathComponent,
            kind: kind,
            storedPath: destination.path,
            byteCount: size,
            textContent: text
        )
    }

    // MARK: - Project knowledge

    /// Copies files into the project's knowledge folder and returns their names.
    static func importKnowledge(_ urls: [URL], into projectID: UUID) -> [String] {
        let folder = knowledgeFolder(for: projectID)
        var names: [String] = []
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            var destination = folder.appendingPathComponent(url.lastPathComponent)
            // Never overwrite a file already in the project: suffix the copy.
            var counter = 2
            while FileManager.default.fileExists(atPath: destination.path) {
                let base = url.deletingPathExtension().lastPathComponent
                let ext = url.pathExtension
                destination = folder.appendingPathComponent(ext.isEmpty ? "\(base) \(counter)" : "\(base) \(counter).\(ext)")
                counter += 1
            }
            do {
                try FileManager.default.copyItem(at: url, to: destination)
                names.append(destination.lastPathComponent)
            } catch {
                log.error("Knowledge import failed: \(error.localizedDescription, privacy: .public)")
            }
        }
        return names
    }

    static func knowledgeURL(_ name: String, in projectID: UUID) -> URL? {
        let url = knowledgeFolder(for: projectID).appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    static func removeKnowledge(_ name: String, in projectID: UUID) {
        guard let url = knowledgeURL(name, in: projectID) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - Opening

    /// Opens with the default app. Returns false when the file is missing.
    @discardableResult
    static func open(_ url: URL?) -> Bool {
        guard let url, FileManager.default.fileExists(atPath: url.path) else { return false }
        return NSWorkspace.shared.open(url)
    }

    static func reveal(_ url: URL?) {
        guard let url else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    // MARK: - Export

    /// Saves text through a save panel. Returns the URL written, nil on cancel or failure.
    @discardableResult
    static func export(_ text: String, suggestedName: String, type: UTType = .markdown) -> URL? {
        let panel = NSSavePanel()
        panel.title = "Export"
        panel.nameFieldStringValue = sanitized(suggestedName) + "." + (type.preferredFilenameExtension ?? "md")
        panel.allowedContentTypes = [type]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            log.error("Export failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private static func sanitized(_ name: String) -> String {
        let cleaned = name
            .components(separatedBy: CharacterSet(charactersIn: "/:\\?%*|\"<>"))
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Untitled" : String(cleaned.prefix(80))
    }
}

extension UTType {
    nonisolated static let markdown = UTType(filenameExtension: "md") ?? .plainText
}
