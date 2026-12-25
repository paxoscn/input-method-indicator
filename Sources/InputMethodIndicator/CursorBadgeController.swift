import AppKit
import InputMethodIndicatorCore

/// A borderless panel that never becomes key/main and never receives mouse
/// events. It is layered above normal windows so the badge stays visible over
/// full-screen apps as well.
private final class BadgePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Keeps a small badge window next to the mouse pointer.
///
/// The pointer is read with `NSEvent.mouseLocation` and the panel is moved on a
/// timer. This avoids global event monitors / event taps, so the app does not
/// need Accessibility or Input Monitoring permission.
final class CursorBadgeController {
    /// Gap from the pointer hot spot to the badge: `x` to the right, `y` down.
    var offset = CGPoint(x: 14, y: 12)

    private(set) var isPaused = false

    private let panel: BadgePanel
    private let imageView: NSImageView
    private var currentImage: NSImage?
    private let edgeMargin: CGFloat = 2

    init() {
        let initialFrame = NSRect(x: -2000, y: -2000, width: 36, height: 36)
        panel = BadgePanel(
            contentRect: initialFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.animationBehavior = .none
        panel.isMovable = false
        panel.isMovableByWindowBackground = false
        panel.acceptsMouseMovedEvents = false

        let container = NSView(frame: NSRect(origin: .zero, size: initialFrame.size))
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.clear.cgColor

        imageView = NSImageView(frame: container.bounds)
        imageView.autoresizingMask = [.width, .height]
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.imageAlignment = .alignCenter
        imageView.isEditable = false
        imageView.animates = false
        container.addSubview(imageView)

        panel.contentView = container
    }

    /// Replaces the badge image. The panel is resized to match `image.size`.
    func setImage(_ image: NSImage) {
        currentImage = image
        imageView.image = image
        if !isPaused {
            updatePosition(forceFrame: true)
        }
    }

    /// Pausing hides the badge; resuming shows it again at the pointer.
    func setPaused(_ paused: Bool) {
        guard paused != isPaused else { return }
        isPaused = paused
        if paused {
            panel.orderOut(nil)
        } else {
            updatePosition(forceFrame: true)
        }
    }

    /// Called frequently (about 60 Hz) by the app's pointer tracking timer.
    func tick() {
        guard !isPaused, currentImage != nil else { return }
        updatePosition(forceFrame: false)
    }

    private func updatePosition(forceFrame: Bool) {
        guard let image = currentImage else { return }
        let pointer = NSEvent.mouseLocation
        let desiredFrame = frameForBadge(size: image.size, near: pointer)

        if forceFrame || desiredFrame != panel.frame {
            panel.setFrame(desiredFrame, display: true)
        }
        if !panel.isVisible {
            panel.orderFrontRegardless()
        }
    }

    /// Computes the badge frame for a pointer position using `BadgeLayout`.
    /// Near a screen edge the badge flips to the opposite side of the pointer
    /// so it stays visible.
    func frameForBadge(size: NSSize, near pointer: NSPoint) -> NSRect {
        BadgeLayout.frame(
            badgeSize: size,
            pointer: pointer,
            offset: offset,
            screenVisibleFrame: screen(containing: pointer)?.visibleFrame,
            edgeMargin: edgeMargin
        )
    }

    private func screen(containing point: NSPoint) -> NSScreen? {
        let screens = NSScreen.screens
        if let exact = screens.first(where: { NSMouseInRect(point, $0.frame, false) }) {
            return exact
        }
        return screens.min {
            screenDistance(from: point, to: $0.frame) < screenDistance(from: point, to: $1.frame)
        } ?? NSScreen.main
    }

    private func screenDistance(from point: NSPoint, to frame: NSRect) -> CGFloat {
        let dx = max(max(frame.minX - point.x, 0), point.x - frame.maxX)
        let dy = max(max(frame.minY - point.y, 0), point.y - frame.maxY)
        return dx + dy
    }
}
