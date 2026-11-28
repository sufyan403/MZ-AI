//
//  ZoomableCanvas.swift
//  MZ-AI-Workspace
//
//  Zoom and pan for the board, with the feel of an NSScrollView:
//  pinch to magnify around the fingers, two-finger scroll (with the system's
//  momentum), ⌘-scroll to zoom at the pointer, double-tap smart zoom, and
//  animated zoom / fit from the controls.
//
//  The transform itself is SwiftUI (scale + offset), so every click, drag and
//  drop on the board lands exactly under the pointer at any zoom. Trackpad
//  and key events are read from AppKit by a small catcher view.
//

import SwiftUI
import AppKit

/// Owns the board's zoom and pan. `pan` is where board (0, 0) sits on screen.
@MainActor
@Observable
final class CanvasController {

    static let minZoom: CGFloat = 0.2
    static let maxZoom: CGFloat = 4
    static let steps: [CGFloat] = [0.2, 0.25, 0.33, 0.5, 0.68, 0.8, 1.0, 1.25, 1.5, 2.0, 3.0, 4.0]

    private(set) var zoom: CGFloat = 0.8
    private(set) var pan: CGSize = .zero
    /// Size of the visible canvas, in screen points.
    var viewport: CGSize = .zero

    /// Called whenever the zoom changes.
    @ObservationIgnored var onZoomChange: (CGFloat) -> Void = { _ in }
    /// Keys pressed while the board is on screen and no text is being edited.
    /// Return true when handled.
    @ObservationIgnored var onKey: (NSEvent) -> Bool = { _ in false }
    /// Last pointer position over the canvas, in canvas (screen) points.
    @ObservationIgnored var pointer: CGPoint?

    @ObservationIgnored private var animation: Task<Void, Never>?

    // MARK: Coordinates

    func toBoard(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - pan.width) / zoom, y: (point.y - pan.height) / zoom)
    }

    func toScreen(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x * zoom + pan.width, y: point.y * zoom + pan.height)
    }

    /// Top-left of the visible area, in board coordinates.
    var visibleOrigin: CGPoint { toBoard(.zero) }

    private var viewportCenter: CGPoint {
        CGPoint(x: viewport.width / 2, y: viewport.height / 2)
    }

    // MARK: Immediate changes

    /// Zooms so the board point under `anchor` stays under it.
    func setZoom(_ value: CGFloat, around anchor: CGPoint) {
        let clamped = min(max(value, Self.minZoom), Self.maxZoom)
        let boardPoint = toBoard(anchor)
        zoom = clamped
        pan = CGSize(width: anchor.x - boardPoint.x * clamped, height: anchor.y - boardPoint.y * clamped)
        onZoomChange(clamped)
    }

    func scroll(by delta: CGSize) {
        animation?.cancel()
        pan.width += delta.width
        pan.height += delta.height
    }

    func setPan(_ value: CGSize) {
        animation?.cancel()
        pan = value
    }

    /// Puts a board rectangle in the middle of the view at the current zoom.
    func center(on rect: CGRect) {
        animation?.cancel()
        pan = CGSize(width: viewport.width / 2 - rect.midX * zoom, height: viewport.height / 2 - rect.midY * zoom)
    }

    /// A board opening: given zoom, centred on its content.
    func show(_ rect: CGRect?, zoom value: CGFloat) {
        animation?.cancel()
        zoom = value
        onZoomChange(value)
        center(on: rect ?? CGRect(x: 0, y: 0, width: 1_200, height: 700))
    }

    // MARK: Animated changes

    /// Animated zoom around the pointer when it's over the canvas, otherwise
    /// around the middle of the view. That point stays put on screen.
    func zoom(to value: CGFloat, aroundPointer: Bool = false) {
        var anchor = viewportCenter
        if aroundPointer, let pointer, CGRect(origin: .zero, size: viewport).contains(pointer) {
            anchor = pointer
        }
        animateZoom(to: value, around: anchor)
    }

    func zoomIn(aroundPointer: Bool = false) {
        zoom(to: Self.steps.first(where: { $0 > zoom + 0.01 }) ?? Self.maxZoom, aroundPointer: aroundPointer)
    }

    func zoomOut(aroundPointer: Bool = false) {
        zoom(to: Self.steps.last(where: { $0 < zoom - 0.01 }) ?? Self.minZoom, aroundPointer: aroundPointer)
    }

    func animateZoom(to value: CGFloat, around anchor: CGPoint) {
        let target = min(max(value, Self.minZoom), Self.maxZoom)
        let start = zoom
        run(frames: 12) { [weak self] t in
            // Geometric interpolation feels even in both directions.
            self?.setZoom(start * pow(target / start, t), around: anchor)
        }
    }

    /// Animated fit of a board rectangle into the view.
    func fit(_ rect: CGRect?) {
        guard viewport.width > 0, viewport.height > 0 else { return }
        guard let rect, rect.width > 0, rect.height > 0 else {
            animateZoom(to: 1, around: viewportCenter)
            return
        }
        let padding: CGFloat = 80
        let target = min(
            max(min((viewport.width - padding * 2) / rect.width, (viewport.height - padding * 2) / rect.height), Self.minZoom),
            1.5
        )
        let targetPan = CGSize(
            width: viewport.width / 2 - rect.midX * target,
            height: viewport.height / 2 - rect.midY * target
        )
        let startZoom = zoom, startPan = pan
        run(frames: 16) { [weak self] t in
            guard let self else { return }
            self.zoom = startZoom * pow(target / startZoom, t)
            self.pan = CGSize(
                width: startPan.width + (targetPan.width - startPan.width) * t,
                height: startPan.height + (targetPan.height - startPan.height) * t
            )
            self.onZoomChange(self.zoom)
        }
    }

    private func run(frames: Int, step: @escaping (CGFloat) -> Void) {
        animation?.cancel()
        animation = Task { @MainActor in
            for frame in 1...frames {
                guard !Task.isCancelled else { return }
                let t = CGFloat(frame) / CGFloat(frames)
                step(1 - pow(1 - t, 3))
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    // MARK: Trackpad and wheel

    fileprivate func handle(_ event: NSEvent, at point: CGPoint) -> Bool {
        switch event.type {
        case .scrollWheel:
            let precise = event.hasPreciseScrollingDeltas
            if event.modifierFlags.contains(.command) {
                // ⌘-scroll zooms around the pointer.
                let factor = exp(event.scrollingDeltaY * (precise ? 0.008 : 0.08))
                animation?.cancel()
                setZoom(zoom * factor, around: point)
            } else {
                // Two-finger scroll pans; the system supplies momentum.
                let scale: CGFloat = precise ? 1 : 10
                scroll(by: CGSize(width: event.scrollingDeltaX * scale, height: event.scrollingDeltaY * scale))
            }
            return true
        case .magnify:
            animation?.cancel()
            setZoom(zoom * (1 + event.magnification), around: point)
            return true
        case .smartMagnify:
            // Double-tap: to 100% at the fingers, or back out to half.
            animateZoom(to: abs(zoom - 1) > 0.05 ? 1 : 0.5, around: point)
            return true
        default:
            return false
        }
    }
}

// MARK: - Content transform

/// Scales and moves the board. Kept separate so only this view re-renders
/// while panning and zooming.
struct CanvasTransform<Content: View>: View {
    var controller: CanvasController
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .scaleEffect(controller.zoom, anchor: .topLeading)
            .offset(controller.pan)
    }
}

// MARK: - Dotted ground

/// The dotted ground in screen space, kept in step with pan and zoom.
struct CanvasGround: View {
    var controller: CanvasController
    var theme: MuseTheme

    var body: some View {
        let zoom = controller.zoom
        let origin = controller.visibleOrigin
        Canvas { context, size in
            // Thin the grid out when zoomed far out so it never turns to noise.
            var spacing: CGFloat = 26
            while spacing * zoom < 14 { spacing *= 2 }
            let step = spacing * zoom
            let dot = max(1.2, min(2.2, 1.6 * zoom))
            let firstX = (origin.x / spacing).rounded(.up) * spacing
            let firstY = (origin.y / spacing).rounded(.up) * spacing
            var y = (firstY - origin.y) * zoom
            while y < size.height {
                var x = (firstX - origin.x) * zoom
                while x < size.width {
                    context.fill(
                        Path(ellipseIn: CGRect(x: x - dot / 2, y: y - dot / 2, width: dot, height: dot)),
                        with: .color(theme.canvasDot)
                    )
                    x += step
                }
                y += step
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Event catcher

/// An invisible view over the canvas that feeds trackpad, wheel, pointer and
/// key events to the controller. It never takes clicks.
struct CanvasEventCatcher: NSViewRepresentable {
    var controller: CanvasController

    func makeNSView(context: Context) -> CatcherView {
        let view = CatcherView()
        view.controller = controller
        return view
    }

    func updateNSView(_ view: CatcherView, context: Context) {
        view.controller = controller
    }

    final class CatcherView: NSView {
        weak var controller: CanvasController?
        private var monitor: Any?
        private var tracking: NSTrackingArea?

        override var isFlipped: Bool { true }

        /// Clicks fall through to the SwiftUI board underneath.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let tracking { removeTrackingArea(tracking) }
            let area = NSTrackingArea(
                rect: .zero,
                options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(area)
            tracking = area
        }

        override func mouseMoved(with event: NSEvent) {
            controller?.pointer = convert(event.locationInWindow, from: nil)
        }

        override func mouseExited(with event: NSEvent) {
            controller?.pointer = nil
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(
                matching: [.scrollWheel, .magnify, .smartMagnify, .keyDown]
            ) { [weak self] event in
                guard let self, let window = self.window, event.window === window else { return event }
                if event.type == .keyDown {
                    guard window.isKeyWindow,
                          // Typing into a sticky, a note or a field is never a shortcut.
                          !(window.firstResponder is NSTextView),
                          !event.modifierFlags.contains(.command),
                          !event.modifierFlags.contains(.control),
                          !event.modifierFlags.contains(.option)
                    else { return event }
                    let handled = MainActor.assumeIsolated { self.controller?.onKey(event) ?? false }
                    return handled ? nil : event
                }
                let point = self.convert(event.locationInWindow, from: nil)
                guard self.bounds.contains(point) else { return event }
                let handled = MainActor.assumeIsolated { self.controller?.handle(event, at: point) ?? false }
                return handled ? nil : event
            }
        }

        deinit {
            if let monitor { NSEvent.removeMonitor(monitor) }
        }
    }
}
