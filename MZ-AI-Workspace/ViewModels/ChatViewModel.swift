//
//  ChatViewModel.swift
//  MZ-AI-Workspace
//
//  Owns one thread at a time: sending, streaming, stopping, retrying,
//  and the offline queue.
//

import Foundation
import Observation

@MainActor
@Observable
final class ChatViewModel {

    private let store: WorkspaceStore
    private let assistant: AssistantService

    private(set) var chatID: UUID?
    var draft: String = ""
    /// Files waiting in the composer, sent with the next message.
    var attachments: [Attachment] = []
    private(set) var isStreaming = false
    /// Sent while offline — flushed when the connection returns.
    private(set) var queued: [String] = []
    /// The model the next reply is asked of — set from the header picker.
    var model: AssistantModel = .pro
    /// Set by "Jump to"; the thread scrolls to it and clears it.
    var scrollTarget: UUID?

    @ObservationIgnored private var streamTask: Task<Void, Never>?

    init(store: WorkspaceStore, assistant: AssistantService) {
        self.store = store
        self.assistant = assistant
    }

    var chat: Chat? { store.chat(chatID) }
    var project: Project? { store.project(chat?.projectID) }

    var canSend: Bool {
        (!draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty) && !isStreaming
    }

    func select(_ id: UUID?) {
        guard id != chatID else { return }
        cancelStream()
        chatID = id
        draft = ""
        attachments = []
    }

    // MARK: - Sending

    /// Asked before every send; false keeps the draft and sends nothing.
    var allowSend: () -> Bool = { true }
    /// Called when a reply arrives in full.
    var onReplyFinished: () -> Void = {}

    func sendDraft(isOffline: Bool, instructions: String?) {
        guard allowSend() else { return }
        let text = draft
        let files = attachments
        draft = ""
        attachments = []
        send(text, attachments: files, isOffline: isOffline, instructions: instructions)
    }

    func send(_ text: String, attachments files: [Attachment] = [], isOffline: Bool, instructions: String?) {
        var prompt = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if prompt.isEmpty && !files.isEmpty {
            prompt = files.count == 1 ? "Read \(files[0].name)." : "Read these \(files.count) files."
        }
        guard !prompt.isEmpty, var chat = self.chat else { return }

        chat.messages.append(Message(role: .user, text: prompt, attachments: files.isEmpty ? nil : files))

        // A thread named from its first message, the way the design shows it.
        if chat.messages.count == 1 {
            chat.title = String(prompt.prefix(60))
        }

        if isOffline {
            queued.append(prompt)
            chat.messages.append(
                Message(
                    role: .assistant,
                    text: "",
                    failureReason: "You're offline — this goes out as soon as you reconnect."
                )
            )
            store.update(chat)
            return
        }

        store.update(chat)
        startStream(for: prompt, instructions: instructions)
    }

    /// Called when connectivity comes back.
    func flushQueue(instructions: String?) {
        guard !queued.isEmpty, var chat = self.chat else { return }
        let pending = queued
        queued.removeAll()
        chat.messages.removeAll { $0.failureReason != nil && $0.text.isEmpty }
        store.update(chat)
        guard let last = pending.last else { return }
        startStream(for: last, instructions: instructions)
    }

    private func startStream(for prompt: String, instructions: String?) {
        guard var chat = self.chat else { return }

        // Attachments of the prompt being answered travel with the request.
        let files = chat.messages.last(where: { $0.role == .user && $0.text == prompt })?.attachments ?? []
        let request = AssistantRequest(
            prompt: prompt,
            history: chat.messages,
            instructions: instructions,
            model: model,
            attachments: files
        )
        let envelope = assistant.envelope(for: request)
        let placeholder = Message(
            role: .assistant,
            text: "",
            toolRun: envelope.toolRun,
            sources: envelope.sources,
            isStreaming: true
        )
        chat.messages.append(placeholder)
        store.update(chat)

        isStreaming = true
        let messageID = placeholder.id
        let chatID = chat.id

        streamTask = Task { [weak self] in
            guard let self else { return }
            do {
                for try await token in self.assistant.stream(request) {
                    if Task.isCancelled { break }
                    self.append(token, to: messageID, in: chatID)
                }
                self.finishStream(messageID: messageID, chatID: chatID, cancelled: Task.isCancelled)
            } catch is CancellationError {
                self.finishStream(messageID: messageID, chatID: chatID, cancelled: true)
            } catch {
                self.failStream(messageID: messageID, chatID: chatID, reason: BackendError.describe(error))
            }
        }
    }

    private func failStream(messageID: UUID, chatID: UUID, reason: String) {
        isStreaming = false
        streamTask = nil
        guard var chat = store.chat(chatID),
              let index = chat.messages.firstIndex(where: { $0.id == messageID })
        else { return }
        chat.messages[index].isStreaming = false
        if chat.messages[index].text.isEmpty {
            chat.messages[index].failureReason = reason
        } else {
            chat.messages[index].text += "\n\n— \(reason)"
        }
        store.update(chat)
    }

    private func append(_ token: String, to messageID: UUID, in chatID: UUID) {
        guard var chat = store.chat(chatID),
              let index = chat.messages.firstIndex(where: { $0.id == messageID })
        else { return }
        chat.messages[index].text += token
        store.update(chat)
    }

    private func finishStream(messageID: UUID, chatID: UUID, cancelled: Bool) {
        isStreaming = false
        streamTask = nil
        guard var chat = store.chat(chatID),
              let index = chat.messages.firstIndex(where: { $0.id == messageID })
        else { return }
        chat.messages[index].isStreaming = false
        if cancelled && chat.messages[index].text.isEmpty {
            chat.messages[index].failureReason = "Stopped before Muse answered."
        }
        store.update(chat)
        if !cancelled && !chat.messages[index].text.isEmpty {
            onReplyFinished()
        }
    }

    func stop() {
        cancelStream()
    }

    private func cancelStream() {
        streamTask?.cancel()
        streamTask = nil
        isStreaming = false
    }

    // MARK: - Row actions

    func retry(from message: Message, isOffline: Bool, instructions: String?) {
        guard allowSend() else { return }
        guard var chat = self.chat,
              let index = chat.messages.firstIndex(where: { $0.id == message.id })
        else { return }

        // The prompt that produced this reply.
        let prompt = chat.messages[..<index].last(where: { $0.role == .user })?.text
        chat.messages.remove(at: index)
        store.update(chat)
        guard let prompt, !isOffline else { return }
        startStream(for: prompt, instructions: instructions)
    }

    @discardableResult
    func saveToNote(_ message: Message) -> Note? {
        guard var chat = self.chat else { return nil }
        let note = store.makeNote(from: message, in: chat)
        chat.artifacts.append(
            ChatArtifact(kind: .note, title: note.title, detail: "Note · saved from this reply")
        )
        store.update(chat)
        return note
    }

    func copy(_ message: Message) {
        Pasteboard.copy(message.text)
    }

    func rename(to title: String) {
        guard var chat = self.chat, !title.isEmpty else { return }
        chat.title = title
        store.update(chat)
    }

    /// Thumbs up / down. Tapping the same one again clears it.
    func setFeedback(_ feedback: MessageFeedback, for message: Message) {
        guard var chat = self.chat,
              let index = chat.messages.firstIndex(where: { $0.id == message.id })
        else { return }
        chat.messages[index].feedback = chat.messages[index].feedback == feedback ? nil : feedback
        store.update(chat)
    }

    func jump(to message: Message) {
        scrollTarget = message.id
    }

    // MARK: - Composer attachments

    func attach(_ files: [Attachment]) {
        attachments.append(contentsOf: files)
    }

    func removeAttachment(_ attachment: Attachment) {
        attachments.removeAll { $0.id == attachment.id }
    }

    /// Headings in the thread, for the "Jump to" rail.
    var jumpTargets: [Message] {
        (chat?.messages ?? []).filter { $0.role == .user }
    }
}
