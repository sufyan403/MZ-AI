//
//  Glass.swift
//  MZ-AI-Workspace
//
//  The frosted-glass layer: real AppKit vibrancy for the window ground,
//  plus the card / panel / hairline treatments the design repeats everywhere.
//

import SwiftUI
import AppKit

/// NSVisualEffectView bridge — this is what makes the window read as glass
/// over the user's desktop, the way `backdrop-filter: blur(40px)` does in the design.
struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .underWindowBackground
    var blending: NSVisualEffectView.BlendingMode = .behindWindow
    var isEmphasized: Bool = false

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blending
        view.state = .active
        view.isEmphasized = isEmphasized
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
        view.blendingMode = blending
        view.isEmphasized = isEmphasized
    }
}

extension View {

    /// A glass card: translucent fill, hairline border, inset top highlight, soft drop shadow.
    func glassCard(
        _ theme: MuseTheme,
        radius: CGFloat = Metric.cardRadius,
        fill: Color? = nil,
        stroke: Color? = nil,
        shadow: Bool = true
    ) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(fill ?? theme.cardFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(stroke ?? theme.cardStroke, lineWidth: 1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [theme.highlight, .clear],
                            startPoint: .top,
                            endPoint: .center
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(
                color: shadow ? theme.shadow.opacity(theme.isDark ? 0.45 : 0.7) : .clear,
                radius: shadow ? 18 : 0,
                x: 0,
                y: shadow ? 12 : 0
            )
    }

    /// A floating popover surface — toolbars, the Muse panel, the zoom control.
    func glassPopover(_ theme: MuseTheme, radius: CGFloat = Metric.panelRadius) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(theme.popoverFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(theme.cardStroke.opacity(theme.isDark ? 1.3 : 1), lineWidth: 1)
            )
            .shadow(color: theme.shadow.opacity(0.5), radius: 26, y: 16)
    }

    /// A text field / search surface.
    func glassField(_ theme: MuseTheme, radius: CGFloat = Metric.smallRadius, focused: Bool = false) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(theme.fieldFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(focused ? theme.accent : theme.cardStroke, lineWidth: 1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(theme.accent.opacity(focused ? 0.16 : 0), lineWidth: 3)
                    .padding(-2)
            )
            .animation(Motion.hover, value: focused)
    }

    /// 1px separator in the design's hairline colour.
    func hairline(_ theme: MuseTheme, edge: Edge = .bottom) -> some View {
        overlay(alignment: edge == .bottom ? .bottom : (edge == .top ? .top : (edge == .leading ? .leading : .trailing))) {
            Rectangle()
                .fill(theme.hairline)
                .frame(
                    width: (edge == .leading || edge == .trailing) ? 1 : nil,
                    height: (edge == .top || edge == .bottom) ? 1 : nil
                )
        }
    }

    /// The desktop ground: vibrancy, the tint, and the two corner glows from the design.
    func museDesktopBackground(_ theme: MuseTheme) -> some View {
        background {
            ZStack {
                VisualEffectView(material: .underWindowBackground, blending: .behindWindow)
                theme.desktopBase.opacity(theme.isDark ? 0.86 : 0.62)
                RadialGradient(
                    colors: [theme.desktopGlow, .clear],
                    center: UnitPoint(x: 0.14, y: -0.08),
                    startRadius: 0,
                    endRadius: 700
                )
                RadialGradient(
                    colors: [theme.desktopGlow.opacity(0.7), .clear],
                    center: UnitPoint(x: 0.92, y: 0.16),
                    startRadius: 0,
                    endRadius: 620
                )
            }
            .ignoresSafeArea()
        }
    }
}
