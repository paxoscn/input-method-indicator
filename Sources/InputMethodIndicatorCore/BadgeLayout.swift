import CoreGraphics

/// Pure geometry for placing the badge relative to the mouse pointer.
///
/// Coordinates use the AppKit screen convention (origin bottom-left, y up),
/// which is the same space as `NSEvent.mouseLocation` and `NSScreen.frame`.
public enum BadgeLayout {
    /// Computes the badge frame for a pointer position.
    ///
    /// `offset.x` is the gap to the right of the pointer for positive values
    /// and to the left for negative values. `offset.y` is the gap below the
    /// pointer for positive values and above for negative values.
    ///
    /// The preferred placement is tried first; if the badge would leave
    /// `screenVisibleFrame`, its position is mirrored horizontally, vertically,
    /// or both across the pointer. If no mirrored placement fits (for example
    /// on a screen smaller than the badge), the preferred frame is clamped
    /// into the visible area.
    public static func frame(
        badgeSize size: CGSize,
        pointer: CGPoint,
        offset: CGPoint,
        screenVisibleFrame: CGRect?,
        edgeMargin: CGFloat = 2
    ) -> CGRect {
        let width = size.width
        let height = size.height

        // Preferred position.
        let preferredX: CGFloat
        let mirroredX: CGFloat
        if offset.x >= 0 {
            preferredX = pointer.x + offset.x
            mirroredX = pointer.x - offset.x - width
        } else {
            preferredX = pointer.x + offset.x - width
            mirroredX = pointer.x - offset.x
        }

        let preferredY: CGFloat
        let mirroredY: CGFloat
        if offset.y >= 0 {
            preferredY = pointer.y - offset.y - height
            mirroredY = pointer.y + offset.y
        } else {
            preferredY = pointer.y - offset.y
            mirroredY = pointer.y + offset.y - height
        }

        let preferred = CGRect(x: preferredX, y: preferredY, width: width, height: height)

        guard let screenFrame = screenVisibleFrame else {
            return preferred
        }

        let area = screenFrame.insetBy(dx: edgeMargin, dy: edgeMargin)
        let candidates = [
            preferred,
            CGRect(x: mirroredX, y: preferredY, width: width, height: height),
            CGRect(x: preferredX, y: mirroredY, width: width, height: height),
            CGRect(x: mirroredX, y: mirroredY, width: width, height: height)
        ]

        if let fitting = candidates.first(where: { contains(area, $0) }) {
            return fitting
        }

        // No candidate fits: clamp the preferred frame into the visible area.
        let maxX = max(area.minX, area.maxX - width)
        let maxY = max(area.minY, area.maxY - height)
        let x = min(max(preferredX, area.minX), maxX)
        let y = min(max(preferredY, area.minY), maxY)
        return CGRect(x: x, y: y, width: width, height: height)
    }

    private static func contains(_ outer: CGRect, _ inner: CGRect) -> Bool {
        inner.minX >= outer.minX
            && inner.maxX <= outer.maxX
            && inner.minY >= outer.minY
            && inner.maxY <= outer.maxY
    }
}
