//
//  Attachment.swift
//  MZ-AI-Workspace
//
//  A file the user attached to a message. The file is copied into the app's
//  container so it outlives the original; text files keep a readable excerpt
//  so the assistant (local now, an API later) can use them as context.
//

import Foundation
import UniformTypeIdentifiers

struct Attachment: Identifiable, Hashable, Codable {
    enum Kind: String, Codable {
        case text, image, pdf, other
    }

    var id: UUID = UUID()
    var name: String
    var kind: Kind
    /// Path of the copy inside Application Support.
    var storedPath: String
    var byteCount: Int = 0
    /// Plain text pulled out of a text-like file (capped), nil for binaries.
    var textContent: String?
    /// Unused since files travel inline; kept so older workspaces decode.
    var remoteURL: String?

    var url: URL { URL(fileURLWithPath: storedPath) }

    var mimeType: String {
        UTType(filenameExtension: (name as NSString).pathExtension)?.preferredMIMEType ?? "application/octet-stream"
    }


    var systemImage: String {
        switch kind {
        case .text: "doc.text"
        case .image: "photo"
        case .pdf: "doc.richtext"
        case .other: "doc"
        }
    }

    var sizeLabel: String {
        ByteCountFormatter.string(fromByteCount: Int64(byteCount), countStyle: .file)
    }
}

/// Thumbs up / down on a reply.
enum MessageFeedback: String, Codable {
    case good, poor
}
