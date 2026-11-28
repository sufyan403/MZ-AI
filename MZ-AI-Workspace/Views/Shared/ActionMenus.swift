//
//  ActionMenus.swift
//  MZ-AI-Workspace
//
//  Menus shared by chats, notes and boards: Share (copy, export, system
//  share sheet), Move to project, and header-styled menu labels.
//

import SwiftUI

/// The glass "Share" button from the headers, as a menu.
struct ShareMenu: View {
    @Environment(AppModel.self) private var app
    var theme: MuseTheme
    var title: String
    /// The Markdown that Copy, Export and the share sheet hand over.
    var markdown: String
    var height: CGFloat = 32
    var onCopy: () -> Void
    var onExport: () -> Void

    var body: some View {
        if app.isPro {
            menu
        } else {
            // Sharing is Pro: the button opens the premium screen.
            Button { _ = app.requirePro() } label: { label(locked: true) }
                .buttonStyle(.plain)
                .fixedSize()
                .help("Sharing is part of Muse Pro")
        }
    }

    private func label(locked: Bool) -> some View {
        MenuChrome(theme: theme, height: height) {
            HStack(spacing: 7) {
                if locked {
                    Image(systemName: "crown.fill")
                        .font(.muse(10, weight: .semibold))
                        .foregroundStyle(Color(hex: "F2B544"))
                }
                Text("Share").font(.muse(12.5, weight: .medium))
                Image(systemName: Icon.chevronDown)
                    .font(.muse(9, weight: .semibold))
                    .foregroundStyle(theme.textMuted)
            }
            .padding(.horizontal, 11)
        }
    }

    /// The system share picker, anchored to the key window's content.
    private func share() {
        guard let view = NSApp.keyWindow?.contentView else { return }
        let picker = NSSharingServicePicker(items: [markdown])
        let mouse = view.convert(NSApp.keyWindow?.mouseLocationOutsideOfEventStream ?? .zero, from: nil)
        picker.show(relativeTo: NSRect(origin: mouse, size: CGSize(width: 1, height: 1)), of: view, preferredEdge: .minY)
        app.askForRating()
    }

    private var menu: some View {
        Menu {
            Button("Copy as Markdown", systemImage: Icon.copy, action: onCopy)
            Button("Export as Markdown…", systemImage: "square.and.arrow.down", action: onExport)
            Divider()
            Button("Share…", systemImage: Icon.share) {
                share()
            }
        } label: {
            label(locked: false)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Share")
    }
}

/// The square "More actions" button, as a menu.
struct MoreMenu<Content: View>: View {
    var theme: MuseTheme
    var size: CGFloat = 32
    @ViewBuilder var content: () -> Content

    var body: some View {
        Menu {
            content()
        } label: {
            MenuChrome(theme: theme, height: size) {
                Image(systemName: Icon.more)
                    .font(.muse(size > 30 ? 14 : 12, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: size)
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("More actions")
        .accessibilityLabel("More actions")
    }
}

/// Glass chrome for a menu label, matching SoftButton / IconButton.
struct MenuChrome<Content: View>: View {
    var theme: MuseTheme
    var height: CGFloat
    @ViewBuilder var content: () -> Content

    @State private var hovering = false

    var body: some View {
        content()
            .foregroundStyle(theme.textPrimary.opacity(0.92))
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(hovering ? theme.cardFillHover : theme.cardFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(theme.cardStroke, lineWidth: 1)
            )
            .onHover { value in withAnimation(Motion.hover) { hovering = value } }
    }
}

/// "Move to project ▸" — every live project, plus a way out of the current one.
struct MoveToProjectMenu: View {
    @Environment(AppModel.self) private var app
    var currentProjectID: UUID?
    var onMove: (UUID?) -> Void

    var body: some View {
        Menu("Move to Project") {
            let projects = app.store.projects.filter { !$0.isArchived }
            if projects.isEmpty {
                Text("No projects yet")
            }
            ForEach(projects) { project in
                Button {
                    onMove(project.id)
                } label: {
                    if project.id == currentProjectID {
                        Label(project.name, systemImage: "checkmark")
                    } else {
                        Text(project.name)
                    }
                }
                .disabled(project.id == currentProjectID)
            }
            if currentProjectID != nil {
                Divider()
                Button("Remove from Project") { onMove(nil) }
            }
        }
    }
}
