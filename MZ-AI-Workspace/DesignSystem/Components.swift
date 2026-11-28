//
//  Components.swift
//  MZ-AI-Workspace
//
//  The reusable pieces from the design's "Components" artboard:
//  buttons, chips, rows, search field, avatars, labels. Every interactive
//  one carries a hover and press state.
//

import SwiftUI

// MARK: - Press + hover helper

/// Tracks hover and press without a custom ButtonStyle, so the same
/// treatment can wrap buttons, links and rows alike.
private struct Interactive<Content: View>: View {
    var onTap: () -> Void
    @ViewBuilder var content: (_ hovering: Bool, _ pressed: Bool) -> Content

    @State private var hovering = false
    @State private var pressed = false

    var body: some View {
        Button(action: onTap) {
            content(hovering, pressed)
        }
        .buttonStyle(.plain)
        .onHover { value in
            withAnimation(Motion.hover) { hovering = value }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !pressed else { return }
                    withAnimation(Motion.press) { pressed = true }
                }
                .onEnded { _ in
                    withAnimation(Motion.press) { pressed = false }
                }
        )
    }
}

// MARK: - Buttons

/// Filled accent button — "New chat", "Open board", "Create project", send.
struct AccentButton: View {
    let title: String
    var systemImage: String?
    var theme: MuseTheme
    var height: CGFloat = 44
    var fullWidth: Bool = true
    var radius: CGFloat = Metric.controlRadius
    var action: () -> Void

    var body: some View {
        Interactive(onTap: action) { hovering, pressed in
            HStack(spacing: 7) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.muse(height > 38 ? 14 : 12, weight: .bold))
                }
                Text(title)
                    .font(.muse(height > 38 ? 14 : 12.5, weight: .semibold))
            }
            .foregroundStyle(theme.onAccent)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(height: height)
            .padding(.horizontal, fullWidth ? 10 : 14)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(theme.accent)
                    .brightness(hovering ? 0.06 : 0)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [.white.opacity(0.45), .clear], startPoint: .top, endPoint: .center),
                        lineWidth: 1
                    )
            )
            .shadow(color: theme.accent.opacity(hovering ? 0.34 : 0.2), radius: hovering ? 16 : 9, y: 5)
            .scaleEffect(pressed ? 0.98 : 1)
        }
        .accessibilityLabel(title)
    }
}

/// Glass button — "Share", model picker, "Group on board".
struct SoftButton: View {
    let title: String
    var systemImage: String?
    var trailingImage: String?
    var theme: MuseTheme
    var height: CGFloat = 32
    var action: () -> Void

    var body: some View {
        Interactive(onTap: action) { hovering, pressed in
            HStack(spacing: 7) {
                if let systemImage {
                    Image(systemName: systemImage).font(.muse(12, weight: .medium))
                }
                Text(title).font(.muse(12.5, weight: .medium))
                if let trailingImage {
                    Image(systemName: trailingImage)
                        .font(.muse(10, weight: .semibold))
                        .foregroundStyle(theme.textMuted)
                }
            }
            .foregroundStyle(theme.textPrimary.opacity(0.92))
            .frame(height: height)
            .padding(.horizontal, 11)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(hovering ? theme.cardFillHover : theme.cardFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(theme.cardStroke, lineWidth: 1)
            )
            .scaleEffect(pressed ? 0.98 : 1)
        }
    }
}

/// Square icon button — notifications, more, composer tools.
struct IconButton: View {
    let systemImage: String
    var label: String
    var theme: MuseTheme
    var size: CGFloat = 32
    var radius: CGFloat = 9
    var bordered: Bool = true
    var tint: Color?
    var action: () -> Void

    var body: some View {
        Interactive(onTap: action) { hovering, pressed in
            Image(systemName: systemImage)
                .font(.muse(size > 30 ? 14 : 12, weight: .medium))
                .foregroundStyle(tint ?? theme.textSecondary)
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(hovering ? theme.cardFillHover : theme.cardFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(bordered ? theme.cardStroke : .clear, lineWidth: 1)
                )
                .scaleEffect(pressed ? 0.95 : 1)
        }
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Borderless icon button for toolbars and rails.
struct PlainIconButton: View {
    let systemImage: String
    var label: String
    var theme: MuseTheme
    var size: CGFloat = 28
    var isActive: Bool = false
    var action: () -> Void

    var body: some View {
        Interactive(onTap: action) { hovering, pressed in
            Image(systemName: systemImage)
                .font(.muse(size > 34 ? 17 : 13, weight: .medium))
                .foregroundStyle(isActive ? theme.accent : theme.textMuted)
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: size > 34 ? 13 : Metric.tinyRadius, style: .continuous)
                        .fill(isActive ? theme.accentWash : (hovering ? theme.rowHover : .clear))
                )
                .scaleEffect(pressed ? 0.94 : 1)
        }
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Pill chip — suggestions on Home, filters on Projects and Notes.
struct ChipButton: View {
    let title: String
    var isSelected: Bool
    var theme: MuseTheme
    var height: CGFloat = 34
    var action: () -> Void

    var body: some View {
        Interactive(onTap: action) { hovering, pressed in
            Text(title)
                .font(.muse(13, weight: isSelected ? .medium : .regular))
                .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                .frame(height: height)
                .padding(.horizontal, 14)
                .background(
                    Capsule(style: .continuous)
                        .fill(isSelected ? theme.accentWash : (hovering ? theme.cardFillHover : theme.cardFill))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(isSelected ? theme.accent : theme.cardStroke, lineWidth: 1)
                )
                .scaleEffect(pressed ? 0.98 : 1)
        }
        .animation(Motion.select, value: isSelected)
    }
}

/// Underlined tab — project detail.
struct TabButton: View {
    let title: String
    var isSelected: Bool
    var theme: MuseTheme
    var action: () -> Void

    var body: some View {
        Interactive(onTap: action) { hovering, _ in
            Text(title)
                .font(.muse(13, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? theme.textPrimary : (hovering ? theme.textSecondary : theme.textTertiary))
                .frame(height: 36)
                .padding(.horizontal, 12)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(isSelected ? theme.accent : .clear)
                        .frame(height: 2)
                }
        }
        .animation(Motion.select, value: isSelected)
    }
}

// MARK: - Rows

/// Sidebar navigation row and history row.
struct NavRow<Trailing: View>: View {
    let title: String
    let systemImage: String
    var isSelected: Bool
    var theme: MuseTheme
    var height: CGFloat = Metric.navRowHeight
    var iconSize: CGFloat = 14
    var font: Font = .muse(13.5, weight: .medium)
    @ViewBuilder var trailing: () -> Trailing
    var action: () -> Void

    var body: some View {
        Interactive(onTap: action) { hovering, pressed in
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.muse(iconSize, weight: .medium))
                    .foregroundStyle(isSelected ? theme.accent : theme.textMuted)
                    .frame(width: 18)
                Text(title)
                    .font(font)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                trailing()
            }
            .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
            .padding(.horizontal, 10)
            .frame(height: height)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Metric.smallRadius, style: .continuous)
                    .fill(isSelected ? theme.rowSelected : (hovering ? theme.rowHover : .clear))
            )
            .scaleEffect(pressed ? 0.99 : 1)
        }
        .animation(Motion.select, value: isSelected)
    }
}

extension NavRow where Trailing == EmptyView {
    init(
        title: String,
        systemImage: String,
        isSelected: Bool,
        theme: MuseTheme,
        height: CGFloat = Metric.navRowHeight,
        iconSize: CGFloat = 14,
        font: Font = .muse(13.5, weight: .medium),
        action: @escaping () -> Void
    ) {
        self.init(
            title: title,
            systemImage: systemImage,
            isSelected: isSelected,
            theme: theme,
            height: height,
            iconSize: iconSize,
            font: font,
            trailing: { EmptyView() },
            action: action
        )
    }
}

/// Generic hover-highlighted card row (recent items, quick actions, files).
struct HoverCardRow<Content: View>: View {
    var theme: MuseTheme
    var isSelected: Bool = false
    var radius: CGFloat = Metric.controlRadius
    var padding: EdgeInsets = EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12)
    @ViewBuilder var content: () -> Content
    var action: () -> Void

    var body: some View {
        Interactive(onTap: action) { hovering, pressed in
            content()
                .padding(padding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(isSelected ? theme.rowSelected : (hovering ? theme.rowHover : theme.cardFill.opacity(0.55)))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(isSelected ? theme.cardStroke : .clear, lineWidth: 1)
                )
                .scaleEffect(pressed ? 0.995 : 1)
        }
        .animation(Motion.select, value: isSelected)
    }
}

// MARK: - Fields

struct SearchField: View {
    @Binding var text: String
    var placeholder: String
    var theme: MuseTheme
    var shortcut: String?
    var height: CGFloat = 38

    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: Icon.search)
                .font(.muse(12, weight: .medium))
                .foregroundStyle(theme.textMuted)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.muse(13))
                .foregroundStyle(theme.textPrimary)
                .focused($focused)
            if !text.isEmpty {
                PlainIconButton(systemImage: Icon.close, label: "Clear", theme: theme, size: 18) {
                    text = ""
                }
            } else if let shortcut {
                Text(shortcut)
                    .font(.muse(11, weight: .medium))
                    .foregroundStyle(theme.textMuted)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(theme.cardFillHover)
                    )
            }
        }
        .padding(.horizontal, 10)
        .frame(height: height)
        .glassField(theme, focused: focused)
    }
}

// MARK: - Bits

struct SectionLabel: View {
    let text: String
    var theme: MuseTheme

    var body: some View {
        Text(text.uppercased())
            .font(.muse(11, weight: .semibold))
            .tracking(0.9)
            .foregroundStyle(theme.textTertiary)
    }
}

struct Avatar: View {
    let initials: String
    var color: Color
    var size: CGFloat = 24
    var ring: Color?

    var body: some View {
        Text(initials)
            .font(.muse(size * 0.42, weight: .semibold))
            .foregroundStyle(.white.opacity(0.95))
            .frame(width: size, height: size)
            .background(Circle().fill(color))
            .overlay(Circle().strokeBorder(ring ?? .clear, lineWidth: 2))
    }
}

struct AvatarStack: View {
    let people: [Collaborator]
    var theme: MuseTheme
    var size: CGFloat = 24
    var caption: String?

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: -7) {
                ForEach(people) { person in
                    Avatar(
                        initials: person.initials,
                        color: person.color,
                        size: size,
                        ring: theme.isDark ? Color(hex: "1A1A1F") : .white
                    )
                    .help(person.name)
                }
            }
            if let caption {
                Text(caption)
                    .font(.muse(12))
                    .foregroundStyle(theme.textTertiary)
            }
        }
    }
}

struct CountBadge: View {
    let value: Int
    var theme: MuseTheme

    var body: some View {
        Text("\(value)")
            .font(.muse(11))
            .foregroundStyle(theme.textMuted)
            .monospacedDigit()
    }
}

struct LiveDot: View {
    var color: Color
    var size: CGFloat = 6
    var pulses: Bool = false

    @State private var on = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .overlay(
                Circle()
                    .strokeBorder(color.opacity(on ? 0 : 0.6), lineWidth: 2)
                    .scaleEffect(on ? 2.4 : 1)
                    .opacity(pulses ? 1 : 0)
            )
            .onAppear {
                guard pulses else { return }
                withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { on = true }
            }
    }
}

struct ColorSwatchButton: View {
    let color: Color
    var isSelected: Bool
    var size: CGFloat = 20
    var label: String
    var action: () -> Void

    var body: some View {
        Interactive(onTap: action) { hovering, pressed in
            Circle()
                .fill(color)
                .frame(width: size, height: size)
                .overlay(Circle().strokeBorder(.white, lineWidth: isSelected ? 2 : 0))
                .overlay(Circle().strokeBorder(.white.opacity(isSelected ? 0.18 : 0), lineWidth: 2).padding(-2))
                .scaleEffect(pressed ? 0.9 : (hovering ? 1.12 : 1))
        }
        .help(label)
        .accessibilityLabel(label)
    }
}

/// The blinking caret the design shows at the end of a streaming reply.
struct StreamingCaret: View {
    var color: Color
    @State private var visible = true

    var body: some View {
        RoundedRectangle(cornerRadius: 1)
            .fill(color)
            .frame(width: 2, height: 16)
            .opacity(visible ? 1 : 0.1)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.55).repeatForever()) { visible = false }
            }
    }
}

struct EmptyStateView: View {
    let systemImage: String
    let title: String
    let message: String
    var theme: MuseTheme

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.muse(26, weight: .light))
                .foregroundStyle(theme.textMuted)
            Text(title)
                .font(.muse(15, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
            Text(message)
                .font(.muse(13))
                .foregroundStyle(theme.textTertiary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
