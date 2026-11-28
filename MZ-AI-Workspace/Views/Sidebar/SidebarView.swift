//
//  SidebarView.swift
//  MZ-AI-Workspace
//
//  272px of glass: brand, New chat, search, nav, history, upgrade card, account.
//  Top padding leaves room for the real window buttons.
//

import SwiftUI
import AppKit

struct SidebarView: View {
    @Environment(AppModel.self) private var app
    var theme: MuseTheme

    private var store: WorkspaceStore { app.store }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            brand
            AccentButton(title: "New chat", systemImage: Icon.plus, theme: theme) {
                app.newChat()
            }
            .keyboardShortcut("n", modifiers: .command)

            searchField
            nav
            history
            upgradeCard
            account
        }
        .padding(.horizontal, 12)
        .padding(.top, 34)
        .padding(.bottom, 12)
        .frame(width: Metric.sidebarWidth)
        .background(theme.railFill)
        .hairline(theme, edge: .trailing)
    }

    // MARK: Brand

    private var brand: some View {
        HStack(spacing: 10) {
            BrandMark(theme: theme, size: 30)
            Text("MZ Ai")
                .font(.muse(15, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
            Spacer(minLength: 0)
            PlainIconButton(systemImage: Icon.collapse, label: "Collapse sidebar", theme: theme) {
                app.toggleSidebar()
            }
        }
        .padding(.horizontal, 4)
    }

    private var searchField: some View {
        Button {
            app.isSearchPresented = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: Icon.search)
                    .font(.muse(12, weight: .medium))
                    .foregroundStyle(theme.textMuted)
                Text("Search everything")
                    .font(.muse(13))
                    .foregroundStyle(theme.textMuted)
                Spacer(minLength: 0)
                Text("⌘K")
                    .font(.muse(11, weight: .medium))
                    .foregroundStyle(theme.textMuted)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(theme.cardFillHover))
            }
            .padding(.horizontal, 10)
            .frame(height: 38)
            .glassField(theme)
        }
        .buttonStyle(.plain)
    }

    // MARK: Nav

    private var nav: some View {
        VStack(spacing: 2) {
            NavRow(
                title: "Home",
                systemImage: Icon.home,
                isSelected: app.isHomeRoute,
                theme: theme
            ) { app.openHome() }

            NavRow(
                title: "Workspace",
                systemImage: Icon.workspace,
                isSelected: app.isBoardRoute,
                theme: theme,
                trailing: { CountBadge(value: store.boards.count, theme: theme) },
                action: {
                    app.openWorkspace()
                }
            )

            NavRow(
                title: "Notes",
                systemImage: Icon.notes,
                isSelected: app.isNotesRoute,
                theme: theme,
                trailing: { CountBadge(value: store.notes.count, theme: theme) },
                action: { app.openNotes() }
            )

            NavRow(
                title: "Projects",
                systemImage: Icon.projects,
                isSelected: app.isProjectsRoute,
                theme: theme,
                trailing: { CountBadge(value: store.projects.count, theme: theme) },
                action: { app.openProjects() }
            )
        }
    }

    // MARK: History

    private var history: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 3) {
                if !store.pinnedChats.isEmpty {
                    SectionLabel(text: "Pinned", theme: theme)
                        .padding(.horizontal, 10)
                        .padding(.top, 4)
                    ForEach(store.pinnedChats) { chat in
                        chatRow(chat, systemImage: Icon.pin)
                    }
                }

                if !store.todayChats.isEmpty {
                    SectionLabel(text: "Today", theme: theme)
                        .padding(.horizontal, 10)
                        .padding(.top, 8)
                    ForEach(store.todayChats) { chat in
                        chatRow(chat, systemImage: Icon.chat)
                    }
                }

                if store.chats.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("No chats yet")
                            .font(.muse(12.5, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                        Text("Start one with New chat or from Home. They'll be listed here.")
                            .font(.muse(11.5))
                            .foregroundStyle(theme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 10)
                }

                if !store.earlierChats.isEmpty {
                    SectionLabel(text: "Earlier", theme: theme)
                        .padding(.horizontal, 10)
                        .padding(.top, 8)
                    ForEach(store.earlierChats) { chat in
                        chatRow(chat, systemImage: Icon.chat)
                    }
                }
            }
            .padding(.bottom, 4)
        }
        .scrollIndicators(.never)
        .frame(maxHeight: .infinity)
    }

    private func chatRow(_ chat: Chat, systemImage: String) -> some View {
        NavRow(
            title: chat.title,
            systemImage: systemImage,
            isSelected: app.chat.chatID == chat.id && app.isChatRoute,
            theme: theme,
            height: Metric.historyRowHeight,
            iconSize: 12,
            font: .muse(13)
        ) {
            app.open(chat: chat.id)
        }
        .contextMenu {
            Button(chat.isPinned ? "Unpin" : "Pin") { store.togglePin(chat: chat.id) }
            Button("Rename…") { app.renameChat(chat.id) }
            MoveToProjectMenu(currentProjectID: chat.projectID) { app.moveChat(chat.id, to: $0) }
            Divider()
            Button("Copy Title") { Pasteboard.copy(chat.title) }
            Button("Copy as Markdown") { app.copyChat(chat.id) }
            Button("Export as Markdown…") { app.exportChat(chat.id) }
            Divider()
            Button("Delete", role: .destructive) { app.deleteChat(chat.id) }
        }
    }

    // MARK: Upgrade + account

    @ViewBuilder
    private var upgradeCard: some View {
        if !app.isPro {
            ProUpgradeCard { app.presentUpgrade() }
        }
    }

    private var account: some View {
        SettingsButton(theme: theme) { app.openSettings() }
    }
}

/// The sidebar's Settings row: gear tile, label, ⌘, hint.
struct SettingsButton: View {
    var theme: MuseTheme
    var action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "gearshape")
                    .font(.muse(14, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(theme.cardFillHover))
                    .overlay(Circle().strokeBorder(theme.cardStroke, lineWidth: 1))
                Text("Settings")
                    .font(.muse(13.5, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                Spacer(minLength: 0)
                Text("⌘,")
                    .font(.muse(11, weight: .medium))
                    .foregroundStyle(theme.textMuted)
            }
            .padding(7)
            .background(
                RoundedRectangle(cornerRadius: Metric.controlRadius, style: .continuous)
                    .fill(hovering ? theme.rowHover : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { value in withAnimation(Motion.hover) { hovering = value } }
        .help("Settings (⌘,)")
    }
}

/// The accent-filled brand tile with the spark glyph.
struct BrandMark: View {
    var theme: MuseTheme
    var size: CGFloat = 30

    var body: some View {
        Image(systemName: Icon.brand)
            .font(.muse(size * 0.52, weight: .semibold))
            .foregroundStyle(theme.onAccent)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .fill(theme.accent)
            )
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [.white.opacity(0.4), .clear], startPoint: .top, endPoint: .center),
                        lineWidth: 1
                    )
            )
    }
}

/// The "Upgrade to PRO" banner: a soft blue / pink / peach glow on pale
/// glass, sparkles, a black PRO pill and a black capsule button.
struct ProUpgradeCard: View {
    var action: () -> Void

    @State private var hovering = false
    @State private var pressed = false

    private let ink = Color(hex: "141414")

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            sparkles
                .padding(.bottom, 12)

            HStack(spacing: 8) {
                Text("Go further with")
                    .font(.muse(15.5, weight: .bold))
                    .foregroundStyle(ink)
                Text("PRO")
                    .font(.muse(12.5, weight: .heavy))
                    .tracking(0.4)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 4)
                    .background(Capsule(style: .continuous).fill(ink))
            }
            .padding(.bottom, 8)

            Text("Smarter AI tools, quicker replies and unlimited boards.")
                .font(.muse(12.5))
                .lineSpacing(2)
                .foregroundStyle(ink.opacity(0.78))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 14)

            Button(action: action) {
                Text("Get Premium")
                    .font(.muse(13.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(Capsule(style: .continuous).fill(ink.opacity(hovering ? 0.88 : 1)))
                    .scaleEffect(pressed ? 0.97 : 1)
            }
            .buttonStyle(.plain)
            .onHover { value in withAnimation(Motion.hover) { hovering = value } }
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in withAnimation(Motion.press) { pressed = true } }
                    .onEnded { _ in withAnimation(Motion.press) { pressed = false } }
            )
            .accessibilityLabel("Get Muse Premium")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(glow)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.white.opacity(0.55), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
    }

    /// Two four-point sparkles and two plus marks, drawn as outlines.
    private var sparkles: some View {
        Canvas { context, size in
            func star(center: CGPoint, radius: CGFloat) -> Path {
                var path = Path()
                let inner = radius * 0.32
                for i in 0..<8 {
                    let angle = CGFloat(i) * .pi / 4 - .pi / 2
                    let r = i.isMultiple(of: 2) ? radius : inner
                    let point = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
                    if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
                path.closeSubpath()
                return path
            }
            func plus(center: CGPoint, arm: CGFloat) -> Path {
                var path = Path()
                path.move(to: CGPoint(x: center.x - arm, y: center.y))
                path.addLine(to: CGPoint(x: center.x + arm, y: center.y))
                path.move(to: CGPoint(x: center.x, y: center.y - arm))
                path.addLine(to: CGPoint(x: center.x, y: center.y + arm))
                return path
            }
            let style = StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
            let color = GraphicsContext.Shading.color(ink)
            context.stroke(star(center: CGPoint(x: 10, y: 10), radius: 9), with: color, style: style)
            context.stroke(star(center: CGPoint(x: 30, y: 30), radius: 10), with: color, style: style)
            context.stroke(plus(center: CGPoint(x: 31, y: 7), arm: 5), with: color, style: style)
            context.stroke(plus(center: CGPoint(x: 8, y: 32), arm: 5), with: color, style: style)
        }
        .frame(width: 42, height: 42)
        .accessibilityHidden(true)
    }

    /// Pale base with colour bleeding in from three corners.
    private var glow: some View {
        ZStack {
            Color(hex: "E9E9EB")
            RadialGradient(colors: [Color(hex: "5B8CFF"), Color(hex: "5B8CFF").opacity(0)], center: UnitPoint(x: -0.05, y: -0.05), startRadius: 0, endRadius: 200)
            RadialGradient(colors: [Color(hex: "F27BA8"), Color(hex: "F27BA8").opacity(0)], center: UnitPoint(x: 0, y: 1.05), startRadius: 0, endRadius: 175)
            RadialGradient(colors: [Color(hex: "F59A6B"), Color(hex: "F59A6B").opacity(0)], center: UnitPoint(x: 1.05, y: 1.0), startRadius: 0, endRadius: 200)
            RadialGradient(colors: [.white.opacity(0.5), .white.opacity(0)], center: UnitPoint(x: 0.62, y: 0.38), startRadius: 0, endRadius: 110)
        }
        .padding(-12)
        .blur(radius: 8)
    }
}
