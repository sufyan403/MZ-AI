//
//  EmptyIllustration.swift
//  MZ-AI-Workspace
//
//  The friendly empty state: a smiling folder waving its arms, with pages
//  and sparkles floating around it. Drawn as vectors so it is crisp at any
//  size and recolours for light and dark mode. It bobs gently unless the
//  user has Reduce Motion on.
//

import SwiftUI

struct FolderMascot: View {
    var theme: MuseTheme
    /// Width in points; the drawing keeps its 280 × 200 proportions.
    var width: CGFloat = 260

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var palette: Palette { Palette(theme: theme) }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            let t = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                let scale = size.width / 280
                context.scaleBy(x: scale, y: scale)
                draw(in: &context, time: t)
            }
        }
        .frame(width: width, height: width * 200 / 280)
        .accessibilityHidden(true)
    }

    // MARK: Colours

    private struct Palette {
        let outline, back, front, frontShade, face, cheek, paper, paperLine, shadow, gold, dot: Color

        init(theme: MuseTheme) {
            if theme.isDark {
                outline = Color(hex: "C9D3E8")
                back = Color(hex: "36405A")
                front = Color(hex: "2B3346")
                frontShade = Color(hex: "323B51")
                face = Color(hex: "E8EEFA")
                cheek = Color(hex: "E58A9B").opacity(0.55)
                paper = Color(hex: "262C3A")
                paperLine = Color(hex: "7E89A3")
                shadow = Color.black.opacity(0.35)
                gold = Color(hex: "F2C94C")
                dot = Color(hex: "7E89A3")
            } else {
                outline = Color(hex: "2A3044")
                back = Color(hex: "BCC8DE")
                front = Color(hex: "E3E9F3")
                frontShade = Color(hex: "D3DCEA")
                face = Color(hex: "2A3044")
                cheek = Color(hex: "F2A7AE").opacity(0.75)
                paper = Color.white
                paperLine = Color(hex: "AEB6C6")
                shadow = Color.black.opacity(0.10)
                gold = Color(hex: "F2C94C")
                dot = Color(hex: "8C93A6")
            }
        }
    }

    // MARK: Drawing (in a 280 × 200 space)

    private func draw(in context: inout GraphicsContext, time: Double) {
        let p = palette
        let bob = CGFloat(sin(time * 1.6)) * 3
        let sway = sin(time * 1.1)
        let line = StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)

        // Ground shadow — shrinks a touch as the folder rises.
        let shadowWidth = 130 - bob * 2
        context.fill(
            Path(ellipseIn: CGRect(x: 140 - shadowWidth / 2, y: 186, width: shadowWidth, height: 10)),
            with: .color(p.shadow)
        )

        // Sparkles and dots, twinkling.
        func twinkle(_ phase: Double) -> Double { reduceMotion ? 1 : 0.55 + 0.45 * (0.5 + 0.5 * sin(time * 2 + phase)) }
        context.fill(sparkle(center: CGPoint(x: 183, y: 30), radius: 9), with: .color(p.dot.opacity(twinkle(0))))
        context.fill(sparkle(center: CGPoint(x: 145, y: 50), radius: 6.5), with: .color(p.gold.opacity(twinkle(1.3))))
        context.fill(Path(ellipseIn: CGRect(x: 163, y: 13, width: 7, height: 7)), with: .color(p.gold.opacity(twinkle(2.1))))
        context.fill(Path(ellipseIn: CGRect(x: 149, y: 23, width: 8, height: 8)), with: .color(p.dot.opacity(twinkle(0.7))))
        context.fill(Path(ellipseIn: CGRect(x: 209, y: 48, width: 6, height: 6)), with: .color(p.dot.opacity(twinkle(2.8))))
        context.fill(Path(ellipseIn: CGRect(x: 114, y: 67, width: 6, height: 6)), with: .color(p.dot.opacity(twinkle(1.9))))

        // Floating pages.
        drawPaper(in: &context, center: CGPoint(x: 48, y: 160 - bob * 0.6), angle: -24 + sway * 4, squiggle: false, palette: p, line: line)
        drawPaper(in: &context, center: CGPoint(x: 236, y: 128 + bob * 0.6), angle: 20 - sway * 4, squiggle: true, palette: p, line: line)

        // The folder rides on the bob from here down.
        var folder = context
        folder.translateBy(x: 0, y: bob)

        // Arms, waving.
        let wave = CGFloat(sway) * 4
        var leftArm = Path()
        leftArm.move(to: CGPoint(x: 66, y: 119))
        leftArm.addLine(to: CGPoint(x: 46, y: 103 - wave))
        var rightArm = Path()
        rightArm.move(to: CGPoint(x: 190, y: 119))
        rightArm.addLine(to: CGPoint(x: 210, y: 101 + wave))
        for arm in [leftArm, rightArm] {
            folder.stroke(arm, with: .color(p.outline), style: StrokeStyle(lineWidth: 9, lineCap: .round))
            folder.stroke(arm, with: .color(p.front), style: StrokeStyle(lineWidth: 5.4, lineCap: .round))
        }

        // Back of the folder, with its tab.
        var back = Path()
        back.move(to: CGPoint(x: 78, y: 66))
        back.addQuadCurve(to: CGPoint(x: 86, y: 58), control: CGPoint(x: 78, y: 58))
        back.addLine(to: CGPoint(x: 116, y: 58))
        back.addQuadCurve(to: CGPoint(x: 123, y: 64), control: CGPoint(x: 122, y: 58))
        back.addLine(to: CGPoint(x: 126, y: 68))
        back.addLine(to: CGPoint(x: 192, y: 68))
        back.addQuadCurve(to: CGPoint(x: 200, y: 76), control: CGPoint(x: 200, y: 68))
        back.addLine(to: CGPoint(x: 197, y: 150))
        back.addLine(to: CGPoint(x: 80, y: 150))
        back.closeSubpath()
        folder.fill(back, with: .color(p.back))
        folder.stroke(back, with: .color(p.outline), style: line)

        // A coin of light peeking out between the panels.
        folder.fill(Path(ellipseIn: CGRect(x: 125, y: 70, width: 12, height: 12)), with: .color(p.gold))

        // Front panel.
        let frontRect = CGRect(x: 62, y: 78, width: 128, height: 82)
        let front = Path(roundedRect: frontRect, cornerRadius: 8, style: .continuous)
        folder.fill(front, with: .color(p.front))
        // Soft shade along the bottom edge.
        var shade = Path()
        shade.addRoundedRect(in: CGRect(x: frontRect.minX, y: frontRect.maxY - 14, width: frontRect.width, height: 14), cornerSize: CGSize(width: 8, height: 8))
        folder.fill(shade, with: .color(p.frontShade))
        folder.stroke(front, with: .color(p.outline), style: line)

        // Two little highlight dashes near the top edge.
        for segment in [(150.0, 158.0), (164.0, 182.0)] {
            var dash = Path()
            dash.move(to: CGPoint(x: segment.0, y: 85))
            dash.addLine(to: CGPoint(x: segment.1, y: 85))
            folder.stroke(dash, with: .color(p.outline), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }

        // Face: blinking eyes, cheeks, open smile.
        let blink = reduceMotion ? 1 : (Int(time * 10) % 42 == 0 ? 0.15 : 1)
        for x in [107.0, 145.0] {
            let eye = CGRect(x: x - 4, y: 116 - 4 * blink, width: 8, height: 8 * blink)
            folder.fill(Path(ellipseIn: eye), with: .color(p.face))
        }
        folder.fill(Path(roundedRect: CGRect(x: 92, y: 128, width: 10, height: 5), cornerRadius: 2.5), with: .color(p.cheek))
        folder.fill(Path(roundedRect: CGRect(x: 150, y: 128, width: 10, height: 5), cornerRadius: 2.5), with: .color(p.cheek))
        var smile = Path()
        smile.move(to: CGPoint(x: 116, y: 128))
        smile.addQuadCurve(to: CGPoint(x: 136, y: 128), control: CGPoint(x: 126, y: 128))
        smile.addArc(center: CGPoint(x: 126, y: 128), radius: 10, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
        smile.closeSubpath()
        folder.fill(smile, with: .color(p.face))
    }

    private func drawPaper(in context: inout GraphicsContext, center: CGPoint, angle: Double, squiggle: Bool, palette p: Palette, line: StrokeStyle) {
        var page = context
        page.translateBy(x: center.x, y: center.y)
        page.rotate(by: .degrees(angle))
        let rect = CGRect(x: -22, y: -26, width: 44, height: 52)
        let sheet = Path(roundedRect: rect, cornerRadius: 3)
        page.fill(sheet, with: .color(p.paper))
        page.stroke(sheet, with: .color(p.outline), style: line)
        if squiggle {
            var mark = Path()
            mark.move(to: CGPoint(x: -9, y: -6))
            mark.addCurve(to: CGPoint(x: 4, y: -4), control1: CGPoint(x: -6, y: -16), control2: CGPoint(x: 6, y: -14))
            mark.addCurve(to: CGPoint(x: -8, y: 12), control1: CGPoint(x: 2, y: 4), control2: CGPoint(x: -10, y: 8))
            mark.addLine(to: CGPoint(x: 10, y: 12))
            page.stroke(mark, with: .color(p.paperLine), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
        } else {
            for (index, width) in [26.0, 22.0, 26.0, 16.0].enumerated() {
                var rule = Path()
                let y = -12 + Double(index) * 7
                rule.move(to: CGPoint(x: -13, y: y))
                rule.addLine(to: CGPoint(x: -13 + width, y: y))
                page.stroke(rule, with: .color(p.paperLine), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            }
        }
    }

    private func sparkle(center: CGPoint, radius: CGFloat) -> Path {
        var path = Path()
        let inner = radius * 0.28
        for i in 0..<8 {
            let angle = CGFloat(i) * .pi / 4 - .pi / 2
            let r = i.isMultiple(of: 2) ? radius : inner
            let point = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/// A full empty state: the mascot, a title, a line of help and up to two buttons.
struct EmptyHero: View {
    struct Action {
        var title: String
        var systemImage: String?
        var perform: () -> Void
    }

    var title: String
    var message: String
    var theme: MuseTheme
    var illustrationWidth: CGFloat = 260
    var primary: Action?
    var secondary: Action?

    var body: some View {
        VStack(spacing: 0) {
            FolderMascot(theme: theme, width: illustrationWidth)
                .padding(.bottom, 14)
            Text(title)
                .font(.museDisplay(22))
                .foregroundStyle(theme.textPrimary)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.muse(13.5))
                .lineSpacing(2)
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            if primary != nil || secondary != nil {
                HStack(spacing: 10) {
                    if let primary {
                        AccentButton(title: primary.title, systemImage: primary.systemImage, theme: theme, height: 36, fullWidth: false, radius: 11, action: primary.perform)
                    }
                    if let secondary {
                        SoftButton(title: secondary.title, systemImage: secondary.systemImage, theme: theme, height: 36, action: secondary.perform)
                    }
                }
                .padding(.top, 18)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
