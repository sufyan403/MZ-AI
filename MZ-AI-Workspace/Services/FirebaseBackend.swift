//
//  FirebaseBackend.swift
//  MZ-AI-Workspace
//
//  Muse's backend: two Firebase HTTP functions (`onRequest`) in front of
//  OpenRouter — see Firebasefunctions/MuseAIopenRouter/functions/index.js.
//
//    chat       — text-only conversations.
//    uploadFile — conversations whose messages carry files (PDF, image,
//                 audio) inline as data URLs.
//
//  Both take the OpenRouter /chat/completions body as-is (POST JSON, no API
//  key) and, with `stream: true`, answer with OpenRouter's server-sent events.
//  Only `meta/muse-*` models are accepted.
//

import Foundation
import FirebaseCore
import FirebaseAppCheck
import os

// MARK: - Configuration

enum BackendConfig {
    /// Region the functions are deployed to.
    static let region = "us-central1"
    /// Used when Firebase isn't configured (it normally comes from GoogleService-Info.plist).
    static let fallbackProjectID = "mz-ai-aaa8a"

    static let chatFunction = "chat"
    static let fileChatFunction = "uploadFile"

    /// Seconds before giving up on a reply (the functions allow 540).
    static let timeout: TimeInterval = 300

    /// Longest reply, in tokens. Without it OpenRouter reserves the model's
    /// maximum (65,536) up front, which fails on a small credit balance.
    static let maxTokens = 4_096

    /// HTTP functions accept bodies up to 32 MB; files grow by a third as
    /// base64, so keep the raw files in one message under this.
    static let maxFileBytes = 20 * 1_024 * 1_024

    /// Models behind the picker. The function only accepts `meta/muse-*`;
    /// its default is `meta/muse-spark-1.3`.
    static func openRouterModel(for model: AssistantModel) -> String {
        switch model {
        case .pro: "meta/muse-spark-1.3"
        case .standard: "meta/muse-spark-1.3"
        case .mini: "meta/muse-spark-1.3"
        }
    }

    /// Sent as the first system message of every chat.
    static let systemPrompt = """
    You are Muse, the assistant inside a workspace of chats, boards (sticky-note canvases) and notes. \
    Answer clearly and concisely. Use short paragraphs, numbered steps or bullet lists when they help. \
    When the user attaches files, read them before answering and refer to them by name.
    """

    @MainActor
    static func endpoint(_ function: String) -> URL {
        let project = FirebaseApp.app()?.options.projectID ?? fallbackProjectID
        return URL(string: "https://\(region)-\(project).cloudfunctions.net/\(function)")!
    }
}

// MARK: - Setup

enum FirebaseSetup {
    private static let log = Logger(subsystem: "co.mz.ai.workspace", category: "firebase")

    /// Call once, before anything touches Firebase.
    static func configure() {
        guard FirebaseApp.app() == nil else { return }
        #if DEBUG
        AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
        #else
        AppCheck.setAppCheckProviderFactory(DeviceCheckProviderFactory())
        #endif
        FirebaseApp.configure()
        log.info("Firebase configured")
    }
}

// MARK: - Errors

struct BackendError: LocalizedError {
    var message: String
    var errorDescription: String? { message }

    /// Turns HTTP / network errors into something a person can act on.
    static func describe(_ error: Error) -> String {
        if let backend = error as? BackendError { return backend.message }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            switch nsError.code {
            case NSURLErrorTimedOut:
                return "Muse took too long to answer. Try again, or ask for something shorter."
            case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost:
                return "You're offline. Reconnect and try again."
            default:
                return "Muse couldn't reach the server. Check your connection and try again."
            }
        }
        return error.localizedDescription
    }

    /// Reads `{ error: "…" }` (the function) or `{ error: { message } }` (OpenRouter).
    static func fromResponse(status: Int, body: Data) -> BackendError {
        var detail: String?
        if let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any] {
            if let text = object["error"] as? String {
                detail = text
            } else if let error = object["error"] as? [String: Any] {
                detail = error["message"] as? String
                if let metadata = error["metadata"] as? [String: Any], let raw = metadata["raw"] as? String, detail == nil {
                    detail = raw
                }
            } else if let message = object["message"] as? String {
                detail = message
            }
        }
        if detail == nil, let text = String(data: body, encoding: .utf8), !text.isEmpty, text.count < 300 {
            detail = text
        }
        let reason = detail ?? HTTPURLResponse.localizedString(forStatusCode: status).capitalized
        switch status {
        case 401, 403:
            return BackendError(message: "The server's model key was refused (\(status)): \(reason)")
        case 402:
            return BackendError(message: "The OpenRouter account is low on credit — add credit or lower BackendConfig.maxTokens. (\(reason))")
        case 404:
            return BackendError(message: "The chat function wasn't found — check it's deployed (\(BackendConfig.region)).")
        case 429:
            return BackendError(message: "Too many requests right now. Wait a moment and try again.")
        default:
            return BackendError(message: "\(reason) (\(status))")
        }
    }
}

// MARK: - Request (OpenRouter chat completions)

enum ChatPayload {

    /// `{ model, messages, max_tokens, stream: true }`. A user message with files uses
    /// OpenRouter content parts, with the file inline:
    ///   text   → { type: "text", text }
    ///   image  → { type: "image_url", image_url: { url: "data:image/png;base64,…" } }
    ///   audio  → { type: "input_audio", input_audio: { data: "<base64>", format: "mp3" } }
    ///   other  → { type: "file", file: { filename, file_data: "data:…;base64,…" } }
    static func make(for request: AssistantRequest) throws -> (body: [String: Any], hasFiles: Bool) {
        var messages: [[String: Any]] = []
        var hasFiles = false

        var system = BackendConfig.systemPrompt
        if let instructions = request.instructions, !instructions.isEmpty {
            system += "\n\nProject instructions — follow these in every answer:\n" + instructions
        }
        messages.append(["role": "system", "content": system])

        // Only the message being answered carries its files as bytes; earlier
        // files are named, so the request stays small.
        let lastUserIndex = request.history.lastIndex { $0.role == .user }

        for (index, message) in request.history.enumerated() {
            if message.failureReason != nil && message.text.isEmpty { continue }
            if message.role == .assistant && message.text.isEmpty { continue }

            let role = message.role == .user ? "user" : "assistant"
            let files = message.attachments ?? []
            guard message.role == .user, !files.isEmpty else {
                messages.append(["role": role, "content": message.text])
                continue
            }
            if index == lastUserIndex {
                let parts = try parts(text: message.text, files: files)
                hasFiles = hasFiles || parts.contains { ($0["type"] as? String) != "text" }
                messages.append(["role": role, "content": parts])
            } else {
                let names = files.map(\.name).joined(separator: ", ")
                messages.append(["role": role, "content": message.text + "\n\n[Attached earlier: \(names)]"])
            }
        }

        return (
            [
                "model": BackendConfig.openRouterModel(for: request.model),
                "messages": messages,
                "max_tokens": BackendConfig.maxTokens,
                "stream": true
            ],
            hasFiles
        )
    }

    private static func parts(text: String, files: [Attachment]) throws -> [[String: Any]] {
        var parts: [[String: Any]] = [["type": "text", "text": text]]
        var total = 0
        for file in files {
            // Text files travel as text — cheaper, and every model reads them.
            if file.kind == .text, let content = file.textContent, !content.isEmpty {
                parts.append(["type": "text", "text": "Attached file “\(file.name)”:\n\n\(content)"])
                continue
            }
            guard let data = try? Data(contentsOf: file.url) else {
                throw BackendError(message: "“\(file.name)” couldn't be read from disk.")
            }
            total += data.count
            guard total <= BackendConfig.maxFileBytes else {
                let limit = ByteCountFormatter.string(fromByteCount: Int64(BackendConfig.maxFileBytes), countStyle: .file)
                throw BackendError(message: "Attachments in one message can't be larger than \(limit) together.")
            }
            let base64 = data.base64EncodedString()
            let mime = file.mimeType
            if file.kind == .image {
                parts.append(["type": "image_url", "image_url": ["url": "data:\(mime);base64,\(base64)"]])
            } else if mime.hasPrefix("audio/") {
                let format = (file.name as NSString).pathExtension.lowercased()
                parts.append(["type": "input_audio", "input_audio": ["data": base64, "format": format.isEmpty ? "mp3" : format]])
            } else {
                parts.append(["type": "file", "file": ["filename": file.name, "file_data": "data:\(mime);base64,\(base64)"]])
            }
        }
        return parts
    }
}

// MARK: - Streaming client

@MainActor
enum FirebaseBackend {

    /// POSTs the body to `chat` (or `uploadFile` when it carries files) and
    /// yields the reply text as OpenRouter streams it.
    static func stream(_ request: AssistantRequest) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task { @MainActor in
                do {
                    let (body, hasFiles) = try ChatPayload.make(for: request)
                    let payload = try JSONSerialization.data(withJSONObject: body)
                    @MainActor func post(_ function: String) async throws -> (URLSession.AsyncBytes, URLResponse, Int) {
                        var urlRequest = URLRequest(url: BackendConfig.endpoint(function))
                        urlRequest.httpMethod = "POST"
                        urlRequest.timeoutInterval = BackendConfig.timeout
                        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
                        urlRequest.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                        urlRequest.httpBody = payload
                        let (bytes, response) = try await URLSession.shared.bytes(for: urlRequest)
                        return (bytes, response, (response as? HTTPURLResponse)?.statusCode ?? 0)
                    }

                    var (bytes, response, status) = try await post(
                        hasFiles ? BackendConfig.fileChatFunction : BackendConfig.chatFunction
                    )
                    // If uploadFile is refused (403: Google blocks the call; 401: its
                    // OpenRouter key is wrong), the chat function takes the same
                    // OpenRouter body, files included.
                    if hasFiles, status == 401 || status == 403 {
                        (bytes, response, status) = try await post(BackendConfig.chatFunction)
                    }
                    guard status == 200 else {
                        var data = Data()
                        for try await byte in bytes { data.append(byte) }
                        throw BackendError.fromResponse(status: status, body: data)
                    }

                    let isStream = (response as? HTTPURLResponse)?
                        .value(forHTTPHeaderField: "Content-Type")?.contains("event-stream") ?? false
                    if !isStream {
                        // A plain JSON reply (stream: false, or a proxy that buffered it).
                        var data = Data()
                        for try await byte in bytes { data.append(byte) }
                        let object = try? JSONSerialization.jsonObject(with: data)
                        if let error = ResponseReader.errorMessage(from: object) { throw BackendError(message: error) }
                        guard let text = ResponseReader.replyText(from: object), !text.isEmpty else {
                            throw BackendError(message: "The server replied, but without any text.")
                        }
                        continuation.yield(text)
                        continuation.finish()
                        return
                    }

                    var receivedText = false
                    for try await line in bytes.lines {
                        try Task.checkCancellation()
                        // SSE: "data: {json}" lines; ":" lines are keep-alive comments.
                        guard line.hasPrefix("data:") else { continue }
                        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        if payload == "[DONE]" { break }
                        guard let data = payload.data(using: .utf8),
                              let chunk = try? JSONSerialization.jsonObject(with: data)
                        else { continue }
                        if let error = ResponseReader.errorMessage(from: chunk) {
                            throw BackendError(message: error)
                        }
                        if let delta = ResponseReader.deltaText(from: chunk), !delta.isEmpty {
                            receivedText = true
                            continuation.yield(delta)
                        }
                    }
                    if !receivedText {
                        throw BackendError(message: "The model finished without writing a reply.")
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

// MARK: - Response (OpenRouter)

enum ResponseReader {

    /// Streaming chunk: `choices[0].delta.content`.
    static func deltaText(from value: Any?) -> String? {
        guard let object = value as? [String: Any],
              let choices = object["choices"] as? [[String: Any]],
              let first = choices.first
        else { return nil }
        if let delta = first["delta"] as? [String: Any] {
            return text(of: delta["content"])
        }
        if let message = first["message"] as? [String: Any] {
            return text(of: message["content"])
        }
        return nil
    }

    /// Whole reply: `choices[0].message.content` (string or text parts).
    static func replyText(from value: Any?) -> String? {
        if let string = value as? String { return string }
        guard let object = value as? [String: Any] else { return nil }
        if let choices = object["choices"] as? [[String: Any]], let first = choices.first,
           let message = first["message"] as? [String: Any], let content = text(of: message["content"]) {
            return content
        }
        return nil
    }

    private static func text(of content: Any?) -> String? {
        if let string = content as? String { return string }
        if let parts = content as? [[String: Any]] {
            let joined = parts.compactMap { $0["text"] as? String }.joined()
            return joined.isEmpty ? nil : joined
        }
        return nil
    }

    /// `{ error: { message } }` (OpenRouter, also mid-stream) or `{ error: "…" }` (the function).
    static func errorMessage(from value: Any?) -> String? {
        guard let object = value as? [String: Any] else { return nil }
        if let error = object["error"] as? [String: Any] {
            return (error["message"] as? String) ?? "The model returned an error."
        }
        if let error = object["error"] as? String { return error }
        return nil
    }
}

// MARK: - Assistant service

/// The assistant, answered by OpenRouter through the Firebase functions.
struct FirebaseAssistantService: AssistantService {

    func envelope(for request: AssistantRequest) -> AssistantReply {
        guard !request.attachments.isEmpty else { return AssistantReply(text: "") }
        let count = request.attachments.count
        return AssistantReply(
            toolRun: ToolRun(
                summary: "Read \(count) attached file\(count == 1 ? "" : "s")",
                detail: request.attachments.map(\.name).joined(separator: ", "),
                systemImage: Icon.attach
            ),
            text: ""
        )
    }

    func stream(_ request: AssistantRequest) -> AsyncThrowingStream<String, Error> {
        FirebaseBackend.stream(request)
    }
}
