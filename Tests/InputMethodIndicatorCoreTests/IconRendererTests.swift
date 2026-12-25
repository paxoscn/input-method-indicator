import AppKit
import XCTest
@testable import InputMethodIndicatorCore

final class IconRendererTests: XCTestCase {
    private var temporaryDirectories: [URL] = []

    override func tearDown() {
        for directory in temporaryDirectories {
            try? FileManager.default.removeItem(at: directory)
        }
        temporaryDirectories.removeAll()
        super.tearDown()
    }

    private func makeTemporaryDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("InputMethodIndicatorRenderTests-\(UUID().uuidString)", isDirectory: true)
        try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        temporaryDirectories.append(url)
        return url
    }

    private func makePNG(at url: URL, width: Int = 40, height: Int = 20) throws {
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            throw ConfigError("test setup: could not create bitmap")
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSColor.systemRed.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        NSGraphicsContext.restoreGraphicsState()
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            throw ConfigError("test setup: could not encode png")
        }
        try png.write(to: url)
    }

    func testBackgroundBadgeAddsShadowPadding() throws {
        let image = try XCTUnwrap(
            IconRenderer.makeImage(for: .text("🐉"), size: 28, showBackground: true)
        )
        // shadow padding = max(2, min(5, 28 * 0.10)) = 2.8
        XCTAssertEqual(image.size.width, 33.6, accuracy: 0.001)
        XCTAssertEqual(image.size.height, 33.6, accuracy: 0.001)

        // Force the drawing handler to run.
        XCTAssertNotNil(image.tiffRepresentation)
    }

    func testPlainIconIsExactlyRequestedSize() throws {
        let image = try XCTUnwrap(
            IconRenderer.makeImage(for: .text("🇬🇧"), size: 24, showBackground: false)
        )
        XCTAssertEqual(image.size.width, 24, accuracy: 0.001)
        XCTAssertEqual(image.size.height, 24, accuracy: 0.001)
        XCTAssertNotNil(image.tiffRepresentation)
    }

    func testTextIconIsTrimmedAndEmptyTextIsRejected() throws {
        let trimmed = IconRenderer.makeImage(for: .text("  A  "), size: 24, showBackground: true)
        XCTAssertNotNil(trimmed)
        XCTAssertNil(IconRenderer.makeImage(for: .text("   "), size: 24, showBackground: true))
        XCTAssertNil(IconRenderer.makeImage(for: .text("A"), size: 0, showBackground: true))
    }

    func testImageIconLoadsAndRenders() throws {
        let directory = makeTemporaryDirectory()
        let url = directory.appendingPathComponent("flag.png")
        try makePNG(at: url)
        XCTAssertNotNil(NSImage(contentsOf: url))

        let image = try XCTUnwrap(
            IconRenderer.makeImage(for: .image(url), size: 32, showBackground: true)
        )
        XCTAssertEqual(image.size.width, 32 + 2 * 3.2, accuracy: 0.001)
        XCTAssertNotNil(image.tiffRepresentation)
    }

    func testMissingImageIconReturnsNil() {
        let missing = makeTemporaryDirectory().appendingPathComponent("missing.png")
        XCTAssertNil(IconRenderer.makeImage(for: .image(missing), size: 28, showBackground: true))
    }

    func testWritePNGProducesValidPNG() throws {
        let directory = makeTemporaryDirectory()
        let url = directory.appendingPathComponent("preview.png")
        let image = try XCTUnwrap(
            IconRenderer.makeImage(for: .text("🐉"), size: 28, showBackground: true)
        )
        try IconRenderer.writePNG(image, to: url)
        let data = try Data(contentsOf: url)
        XCTAssertEqual(Array(data.prefix(8)), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        XCTAssertNotNil(NSBitmapImageRep(data: data))
    }
}
