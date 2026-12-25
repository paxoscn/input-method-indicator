import AppKit

/// Renders emoji / short text or image files into square badge images.
///
/// The image returned for a background badge is slightly larger than `size`
/// because it includes transparent padding for the drop shadow. When
/// `showBackground` is `false` the image is exactly `size` × `size` points.
public enum IconRenderer {
    /// Returns `nil` only when an `.image` icon cannot be loaded or the text is
    /// empty. Text icons always render.
    public static func makeImage(
        for icon: IconSpec,
        size: CGFloat,
        showBackground: Bool
    ) -> NSImage? {
        guard size > 0 else { return nil }

        switch icon {
        case let .text(text):
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            return render(size: size, showBackground: showBackground) { rect, contentRect in
                draw(text: trimmed, centeredIn: contentRect)
            }

        case let .image(url):
            guard let source = NSImage(contentsOf: url),
                  source.isValid,
                  source.size.width > 0,
                  source.size.height > 0 else {
                return nil
            }
            return render(size: size, showBackground: showBackground) { _, contentRect in
                draw(image: source, fittedIn: contentRect)
            }
        }
    }

    /// Writes a rendered badge to `url` as a PNG (used by `--render-preview`).
    public static func writePNG(_ image: NSImage, to url: URL) throws {
        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else {
            throw ConfigError("无法把图案转换为 PNG：\(url.lastPathComponent)")
        }
        do {
            try png.write(to: url, options: .atomic)
        } catch {
            throw ConfigError("无法写入 \(url.path)：\(error.localizedDescription)")
        }
    }

    // MARK: - Drawing

    private static func shadowPadding(for size: CGFloat) -> CGFloat {
        max(2, min(5, size * 0.10))
    }

    private static func render(
        size: CGFloat,
        showBackground: Bool,
        drawContent: @escaping (NSRect, NSRect) -> Void
    ) -> NSImage {
        let padding: CGFloat = showBackground ? shadowPadding(for: size) : 0
        let canvasSide = size + padding * 2

        return NSImage(size: NSSize(width: canvasSide, height: canvasSide), flipped: false) { rect in
            let bubbleRect = NSRect(
                x: rect.midX - size / 2,
                y: rect.midY - size / 2,
                width: size,
                height: size
            )

            let contentRect: NSRect
            if showBackground {
                drawBubble(in: bubbleRect)
                let inset = size * 0.17
                contentRect = bubbleRect.insetBy(dx: inset, dy: inset)
            } else {
                contentRect = bubbleRect.insetBy(dx: 0.5, dy: 0.5)
            }

            drawContent(rect, contentRect)
            return true
        }
    }

    private static func drawBubble(in rect: NSRect) {
        let side = min(rect.width, rect.height)
        let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 0.6, dy: 0.6))
        let lineWidth = max(1.0, min(1.6, side * 0.04))

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.38)
        shadow.shadowBlurRadius = max(1.5, min(4.5, side * 0.09))
        shadow.shadowOffset = NSSize(width: 0, height: -max(0.5, min(2.0, side * 0.05)))
        shadow.set()
        NSColor(calibratedWhite: 0.09, alpha: 0.80).setFill()
        circle.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSColor(calibratedWhite: 1.0, alpha: 0.85).setStroke()
        circle.lineWidth = lineWidth
        circle.stroke()
    }

    private static func draw(text: String, centeredIn target: NSRect) {
        guard target.width > 0, target.height > 0 else { return }

        let referenceSize: CGFloat = 100
        let referenceFont = NSFont.systemFont(ofSize: referenceSize)
        let referenceAttributes: [NSAttributedString.Key: Any] = [.font: referenceFont]
        let referenceBounds = (text as NSString).size(withAttributes: referenceAttributes)
        guard referenceBounds.width > 0, referenceBounds.height > 0 else { return }

        let scale = min(target.width / referenceBounds.width, target.height / referenceBounds.height)
        let fontSize = max(1, referenceSize * scale)

        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: fontSize),
            .foregroundColor: NSColor.white
        ]
        let string = text as NSString
        let bounds = string.size(withAttributes: attributes)
        let origin = NSPoint(
            x: target.midX - bounds.width / 2,
            y: target.midY - bounds.height / 2
        )
        string.draw(at: origin, withAttributes: attributes)
    }

    private static func draw(image: NSImage, fittedIn target: NSRect) {
        guard target.width > 0, target.height > 0 else { return }
        let sourceSize = image.size
        guard sourceSize.width > 0, sourceSize.height > 0 else { return }

        let scale = min(target.width / sourceSize.width, target.height / sourceSize.height)
        let drawSize = NSSize(width: sourceSize.width * scale, height: sourceSize.height * scale)
        let drawRect = NSRect(
            x: target.midX - drawSize.width / 2,
            y: target.midY - drawSize.height / 2,
            width: drawSize.width,
            height: drawSize.height
        )

        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(
            in: drawRect,
            from: .zero,
            operation: .sourceOver,
            fraction: 1.0,
            respectFlipped: true,
            hints: nil
        )
    }
}
