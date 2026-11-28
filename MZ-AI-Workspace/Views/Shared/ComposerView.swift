//
//  ComposerView.swift
//  MZ-AI-Workspace
//
//  The glass composer: used large on Home, compact in a thread.
//  Return sends, Shift-Return makes a new line.
//

import SwiftUI

struct ComposerView: View {
    @Binding var text: String
    var placeholder: String
    var theme: MuseTheme
    var isLarge: Bool = true
    var isStreaming: Bool = false
    var isOffline: Bool = false
    var showsImageButton: Bool = true
    var attachments: [Attachment] = []
    var onSend: () -> Void
    var onStop: () -> Void = {}
    var onAttach: () -> Void = {}
    var onAttachImage: () -> Void = {}
    var onDictate: () -> Void = {}
    var onRemoveAttachment: (Attachment) -> Void = { _ in }
    /// Files dropped onto the composer.
    var onDropFiles: ([URL]) -> Void = { _ in }

    @FocusState private var focused: Bool
    @State private var isDropTargeted = false

    private var canSend: Bool {
        (!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty) && !isStreaming
    }

    var body: some View {
        VStack(spacing: isLarge ? 10 : 8) {
            if !attachments.isEmpty {
                AttachmentStrip(attachments: attachments, theme: theme, onRemove: onRemoveAttachment)
            }
            editor
            controls
        }
        .padding(isLarge ? 14 : 12)
        .glassCard(theme, radius: isLarge ? Metric.cardRadius : 20)
        .overlay(
            RoundedRectangle(cornerRadius: isLarge ? Metric.cardRadius : 20, style: .continuous)
                .strokeBorder(theme.accent.opacity(focused ? 0.45 : 0), lineWidth: 1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: isLarge ? Metric.cardRadius : 20, style: .continuous)
                .strokeBorder(theme.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                .opacity(isDropTargeted ? 1 : 0)
        )
        .animation(Motion.hover, value: focused)
        .animation(Motion.hover, value: isDropTargeted)
        .animation(Motion.select, value: attachments)
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            guard !files.isEmpty else { return false }
            onDropFiles(files)
            return true
        } isTargeted: { isDropTargeted = $0 }
    }

    private var editor: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(placeholder)
                    .font(.muse(isLarge ? 15.5 : 15))
                    .foregroundStyle(theme.textMuted)
                    .padding(.horizontal, 5)
                    .padding(.top, 6)
                    .allowsHitTesting(false)
            }
            TextEditor(text: $text)
                .font(.muse(isLarge ? 15.5 : 15))
                .foregroundStyle(theme.textPrimary)
                .scrollContentBackground(.hidden)
                .background(.clear)
                .focused($focused)
                .frame(minHeight: isLarge ? 54 : 30, maxHeight: isLarge ? 120 : 92)
                .onKeyPress(.return, phases: .down) { press in
                    if press.modifiers.contains(.shift) { return .ignored }
                    guard canSend else { return .handled }
                    onSend()
                    return .handled
                }
        }
    }

    private var controls: some View {
        HStack(spacing: 6) {
            IconButton(systemImage: Icon.attach, label: "Attach a file", theme: theme, size: isLarge ? 34 : 32, radius: Metric.smallRadius, bordered: false, action: onAttach)
            if showsImageButton {
                IconButton(systemImage: Icon.image, label: "Add an image", theme: theme, size: isLarge ? 34 : 32, radius: Metric.smallRadius, bordered: false, action: onAttachImage)
            }
            IconButton(systemImage: Icon.dictate, label: "Dictate", theme: theme, size: isLarge ? 34 : 32, radius: Metric.smallRadius, bordered: false) {
                // Dictation writes into the focused field, so focus the editor first.
                focused = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { onDictate() }
            }

            Spacer(minLength: 8)

            if isOffline {
                Text("Offline — queued")
                    .font(.muse(11.5))
                    .foregroundStyle(Color(hex: "F0796B"))
            } else if isLarge {
                Text("⏎ to send · ⇧⏎ new line")
                    .font(.muse(11.5))
                    .foregroundStyle(theme.textTertiary)
            }

            if isStreaming {
                SoftButton(title: "Stop", systemImage: Icon.stop, theme: theme, action: onStop)
            }

            sendButton
        }
    }

    private var sendButton: some View {
        Button(action: onSend) {
            Image(systemName: Icon.send)
                .font(.muse(15, weight: .bold))
                .foregroundStyle(canSend ? theme.onAccent : theme.textMuted)
                .frame(width: isLarge ? 36 : 34, height: isLarge ? 36 : 34)
                .background(
                    RoundedRectangle(cornerRadius: isLarge ? Metric.controlRadius : 11, style: .continuous)
                        .fill(canSend ? theme.accent : theme.cardFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: isLarge ? Metric.controlRadius : 11, style: .continuous)
                        .strokeBorder(
                            LinearGradient(colors: [.white.opacity(canSend ? 0.45 : 0), .clear], startPoint: .top, endPoint: .center),
                            lineWidth: 1
                        )
                )
        }
        .buttonStyle(.plain)
        .disabled(!canSend)
        .help("Send message")
        .accessibilityLabel("Send message")
        .animation(Motion.hover, value: canSend)
    }
}

/// Attached files above the composer editor, each removable.
struct AttachmentStrip: View {
    var attachments: [Attachment]
    var theme: MuseTheme
    var onRemove: ((Attachment) -> Void)?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(attachments) { attachment in
                    AttachmentChip(attachment: attachment, theme: theme, onRemove: onRemove.map { remove in { remove(attachment) } })
                }
            }
            .padding(.vertical, 1)
        }
        .scrollIndicators(.never)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct AttachmentChip: View {
    var attachment: Attachment
    var theme: MuseTheme
    var onRemove: (() -> Void)?

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: attachment.systemImage)
                .font(.muse(11, weight: .medium))
                .foregroundStyle(theme.accent)
            VStack(alignment: .leading, spacing: 0) {
                Text(attachment.name)
                    .font(.muse(12, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Text(attachment.sizeLabel)
                    .font(.muse(10.5))
                    .foregroundStyle(theme.textMuted)
            }
            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: Icon.close)
                        .font(.muse(9, weight: .bold))
                        .foregroundStyle(theme.textMuted)
                        .frame(width: 16, height: 16)
                        .background(Circle().fill(theme.cardFillHover))
                }
                .buttonStyle(.plain)
                .help("Remove \(attachment.name)")
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, onRemove == nil ? 10 : 6)
        .padding(.vertical, 6)
        .frame(maxWidth: 240, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.cardFill))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(theme.cardStroke, lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { FileService.open(attachment.url) }
        .contextMenu {
            Button("Open") { FileService.open(attachment.url) }
            Button("Show in Finder") { FileService.reveal(attachment.url) }
            if let onRemove {
                Divider()
                Button("Remove", role: .destructive, action: onRemove)
            }
        }
        .help("Double-click to open")
    }
}

/// The single-line "Ask Muse" field used under a note and inside a project.
struct AskField: View {
    @Binding var text: String
    var placeholder: String
    var theme: MuseTheme
    var leadingChip: AnyView?
    var onSend: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            if let leadingChip {
                leadingChip
            } else {
                Image(systemName: Icon.brand)
                    .font(.muse(14, weight: .medium))
                    .foregroundStyle(theme.accent)
            }
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.muse(14))
                .foregroundStyle(theme.textPrimary)
                .focused($focused)
                .onSubmit(onSend)
            Button(action: onSend) {
                Image(systemName: Icon.send)
                    .font(.muse(13, weight: .bold))
                    .foregroundStyle(theme.onAccent)
                    .frame(width: 32, height: 32)
                    .background(
                        RoundedRectangle(cornerRadius: Metric.smallRadius, style: .continuous)
                            .fill(theme.accent)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Send")
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .frame(height: 46)
        .glassCard(theme, radius: 16, shadow: false)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(theme.accent.opacity(focused ? 0.45 : 0), lineWidth: 1)
        )
    }
}
