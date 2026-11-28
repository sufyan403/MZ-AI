//
//  Theme.swift
//  MZ-AI-Workspace
//
//  Design tokens translated from the Muse design canvas.
//  Look: macOS frosted glass — translucent panels over a tinted desktop,
//  hairline borders, inset top highlight, radii 10 / 12 / 18 / 22.
//

import SwiftUI

// MARK: - Accent

/// The four accents offered by the design ("Theme" control on every artboard).
enum MuseAccent: String, CaseIterable, Codable, Identifiable {
    case blue, cyan, violet, mint

    var id: String { rawValue }

    var title: String {
        switch self {
        case .blue: "Blue"
        case .cyan: "Cyan"
        case .violet: "Violet"
        case .mint: "Mint"
        }
    }

    /// Accent on dark glass.
    fileprivate var darkHex: String {
        switch self {
        case .blue: "6FA8FF"
        case .cyan: "5CC8F2"
        case .violet: "A99BF5"
        case .mint: "7DD3C0"
        }
    }

    /// Darkened accent so it still passes contrast on white (design note: light mode).
    fileprivate var lightHex: String {
        switch self {
        case .blue: "2F6FE0"
        case .cyan: "0F7CAE"
        case .violet: "6951CE"
        case .mint: "157F69"
        }
    }

    /// Ink used *on top of* the accent (design uses #07224B on the blue).
    fileprivate var inkHex: String {
        switch self {
        case .blue: "07224B"
        case .cyan: "04222F"
        case .violet: "1B1240"
        case .mint: "05271F"
        }
    }

    var swatch: Color { Color(hex: darkHex) }
}

// MARK: - Desktop tint

/// The tinted desktop behind the window (design: Black / Graphite / Sand).
enum MuseDesktop: String, CaseIterable, Codable, Identifiable {
    case black, graphite, sand

    var id: String { rawValue }

    var title: String {
        switch self {
        case .black: "Black"
        case .graphite: "Graphite"
        case .sand: "Sand"
        }
    }

    fileprivate var darkBase: Color {
        switch self {
        case .black: Color(hex: "07070A")
        case .graphite: Color(hex: "13131A")
        case .sand: Color(hex: "100E0C")
        }
    }

    fileprivate var darkGlow: Color {
        switch self {
        case .black: Color.white.opacity(0.06)
        case .graphite: Color.white.opacity(0.08)
        case .sand: Color(hex: "F0CE9E").opacity(0.16)
        }
    }

    fileprivate var lightBase: Color {
        switch self {
        case .black: Color(hex: "E7EAF2")
        case .graphite: Color(hex: "DFE3EC")
        case .sand: Color(hex: "F1E9DF")
        }
    }

    fileprivate var lightGlow: Color {
        switch self {
        case .black: Color.white.opacity(0.75)
        case .graphite: Color.white.opacity(0.6)
        case .sand: Color(hex: "FFF6E8").opacity(0.85)
        }
    }
}

// MARK: - Appearance

enum MuseAppearance: String, CaseIterable, Codable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "Match system"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

// MARK: - Theme

/// Every colour the app draws with, resolved for one colour scheme + accent.
/// Passed explicitly down the view tree so there is a single source of truth.
struct MuseTheme {

    let isDark: Bool
    let accentKind: MuseAccent
    let desktopKind: MuseDesktop

    // Accent
    let accent: Color
    let onAccent: Color
    /// Accent at ~16% — selected chips, soft buttons, tool strips.
    let accentWash: Color
    /// Accent at ~30% — borders on washed surfaces.
    let accentEdge: Color
    /// Text that sits on an accent wash.
    let onAccentWash: Color
    /// Violet, reserved for "what's new" (design: #A99BF5).
    let violet: Color

    // Surfaces
    let desktopBase: Color
    let desktopGlow: Color
    let windowFill: Color
    let railFill: Color
    let cardFill: Color
    let cardFillHover: Color
    let cardStroke: Color
    let hairline: Color
    let rowHover: Color
    let rowSelected: Color
    let fieldFill: Color
    let canvasFill: Color
    let canvasDot: Color
    let popoverFill: Color
    let scrim: Color

    // Text
    let textPrimary: Color
    let textSecondary: Color
    let textTertiary: Color
    let textMuted: Color

    // Depth
    let highlight: Color
    let shadow: Color

    static func make(_ scheme: ColorScheme, accent: MuseAccent, desktop: MuseDesktop = .black) -> MuseTheme {
        scheme == .dark
            ? dark(accent: accent, desktop: desktop)
            : light(accent: accent, desktop: desktop)
    }

    static func dark(accent: MuseAccent, desktop: MuseDesktop = .black) -> MuseTheme {
        let a = Color(hex: accent.darkHex)
        return MuseTheme(
            isDark: true,
            accentKind: accent,
            desktopKind: desktop,
            accent: a,
            onAccent: Color(hex: accent.inkHex),
            accentWash: a.opacity(0.16),
            accentEdge: a.opacity(0.30),
            onAccentWash: Color(hex: "C8DEFF"),
            violet: Color(hex: "A99BF5"),
            desktopBase: desktop.darkBase,
            desktopGlow: desktop.darkGlow,
            windowFill: Color(hex: "121215").opacity(0.78),
            railFill: Color.white.opacity(0.035),
            cardFill: Color.white.opacity(0.055),
            cardFillHover: Color.white.opacity(0.085),
            cardStroke: Color.white.opacity(0.09),
            hairline: Color.white.opacity(0.07),
            rowHover: Color.white.opacity(0.06),
            rowSelected: Color.white.opacity(0.11),
            fieldFill: Color.white.opacity(0.05),
            canvasFill: Color(hex: "030305").opacity(0.5),
            canvasDot: Color.white.opacity(0.10),
            popoverFill: Color(hex: "16161A").opacity(0.92),
            scrim: Color(hex: "05070C").opacity(0.62),
            textPrimary: Color(hex: "F4F5F9"),
            textSecondary: Color(hex: "B9BFD0"),
            textTertiary: Color(hex: "A7AEC2"),
            textMuted: Color(hex: "8E95A9"),
            highlight: Color.white.opacity(0.09),
            shadow: Color.black.opacity(0.55)
        )
    }

    static func light(accent: MuseAccent, desktop: MuseDesktop = .black) -> MuseTheme {
        let a = Color(hex: accent.lightHex)
        let ink = Color(hex: "0B1424")
        return MuseTheme(
            isDark: false,
            accentKind: accent,
            desktopKind: desktop,
            accent: a,
            onAccent: .white,
            accentWash: a.opacity(0.12),
            accentEdge: a.opacity(0.34),
            onAccentWash: Color(hex: "1B3E78"),
            violet: Color(hex: "6951CE"),
            desktopBase: desktop.lightBase,
            desktopGlow: desktop.lightGlow,
            windowFill: Color.white.opacity(0.82),
            railFill: Color.white.opacity(0.55),
            cardFill: Color.white.opacity(0.78),
            cardFillHover: Color.white.opacity(0.95),
            cardStroke: ink.opacity(0.09),
            hairline: ink.opacity(0.07),
            rowHover: ink.opacity(0.04),
            rowSelected: ink.opacity(0.07),
            fieldFill: Color.white.opacity(0.72),
            canvasFill: Color(hex: "F4F6FA").opacity(0.85),
            canvasDot: ink.opacity(0.10),
            popoverFill: Color.white.opacity(0.96),
            scrim: ink.opacity(0.22),
            textPrimary: Color(hex: "131824"),
            textSecondary: Color(hex: "49536A"),
            textTertiary: Color(hex: "5D6678"),
            textMuted: Color(hex: "79828F"),
            highlight: Color.white.opacity(0.85),
            shadow: Color(hex: "243A5E").opacity(0.18)
        )
    }
}

// MARK: - Metrics

/// Radii, spacing and sizes taken straight from the design spec block.
enum Metric {
    static let windowRadius: CGFloat = 20
    static let cardRadius: CGFloat = 22
    static let panelRadius: CGFloat = 18
    static let controlRadius: CGFloat = 12
    static let smallRadius: CGFloat = 10
    static let tinyRadius: CGFloat = 8

    static let sidebarWidth: CGFloat = 272
    static let railWidth: CGFloat = 76
    static let notesListWidth: CGFloat = 304
    static let rightRailWidth: CGFloat = 272
    static let headerHeight: CGFloat = 56
    static let navRowHeight: CGFloat = 36
    static let historyRowHeight: CGFloat = 34
    static let toolSize: CGFloat = 44

    static let stickyWidth: CGFloat = 148
    static let stickyHeight: CGFloat = 112
}

/// One animation vocabulary for the whole app.
enum Motion {
    static let hover: Animation = .easeOut(duration: 0.16)
    static let press: Animation = .easeOut(duration: 0.11)
    static let select: Animation = .spring(response: 0.34, dampingFraction: 0.84)
    static let panel: Animation = .spring(response: 0.42, dampingFraction: 0.86)
    static let appear: Animation = .easeOut(duration: 0.24)
}

// MARK: - Type

extension Font {
    /// Stand-in for the design's Space Grotesk display face.
    static func museDisplay(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    static func muse(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }

    static let museMono: Font = .system(size: 12.5, weight: .regular, design: .monospaced)
}

// MARK: - Hex

extension Color {
    init(hex: String) {
        var value: UInt64 = 0
        Scanner(string: hex.replacingOccurrences(of: "#", with: "")).scanHexInt64(&value)
        self.init(
            .sRGB,
            red: Double((value & 0xFF0000) >> 16) / 255,
            green: Double((value & 0x00FF00) >> 8) / 255,
            blue: Double(value & 0x0000FF) / 255,
            opacity: 1
        )
    }
}
