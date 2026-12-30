import AppKit
import SnipCore
import XCTest

@testable import Snip

final class CanvasViewTests: XCTestCase {
    private var window: NSWindow!
    private var canvas: CanvasView!

    override func setUpWithError() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "canvas-\(UUID().uuidString).png")
        try blankPNG(width: 600, height: 400).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }

        canvas = CanvasView(shot: try XCTUnwrap(Shot(file: file)))
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 400),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = canvas
    }

    func testTypingABubbleThenDraggingItsTipAndBody() throws {
        canvas.select(tool: .text)
        try click(CGPoint(x: 200, y: 100))
        try type("Make this bigger")
        saveSnapshot("typing")
        XCTAssertTrue(canvas.history.items.isEmpty)

        try drag(CGPoint(x: 200, y: 100), CGPoint(x: 80, y: 60))
        let bubble = try XCTUnwrap(canvas.history.items.first)
        XCTAssertEqual(canvas.history.items.count, 1)
        XCTAssertEqual(bubble.text, "Make this bigger")
        XCTAssertEqual(bubble.end, CGPoint(x: 80, y: 60))

        let body = CGPoint(x: bubble.start.x + 20, y: bubble.start.y)
        try drag(body, CGPoint(x: body.x + 50, y: body.y + 90))
        XCTAssertEqual(canvas.history.items[0].start, CGPoint(x: bubble.start.x + 50, y: bubble.start.y + 90))
        XCTAssertEqual(canvas.history.items[0].end, CGPoint(x: 80, y: 60))
        saveSnapshot("moved")
    }

    func testDrawingThenMovingAnArrow() throws {
        try drag(CGPoint(x: 100, y: 100), CGPoint(x: 300, y: 100))
        try drag(CGPoint(x: 200, y: 100), CGPoint(x: 200, y: 180))

        XCTAssertEqual(canvas.history.items.count, 1)
        XCTAssertEqual(canvas.history.items[0].start, CGPoint(x: 100, y: 180))
        XCTAssertEqual(canvas.history.items[0].end, CGPoint(x: 300, y: 180))

        canvas.undo(nil)
        XCTAssertEqual(canvas.history.items[0].start, CGPoint(x: 100, y: 100))
    }

    func testDrawingInsideABoxKeepsTheBox() throws {
        canvas.select(tool: .box)
        try drag(CGPoint(x: 100, y: 100), CGPoint(x: 400, y: 300))
        canvas.select(tool: .arrow)
        try drag(CGPoint(x: 200, y: 200), CGPoint(x: 300, y: 250))

        XCTAssertEqual(canvas.history.items.map(\.tool), [.box, .arrow])
    }

    private func type(_ text: String) throws {
        let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
        editor.insertText(text, replacementRange: editor.selectedRange())
    }

    private func click(_ point: CGPoint) throws {
        canvas.mouseDown(with: try event(.leftMouseDown, point))
        canvas.mouseUp(with: try event(.leftMouseUp, point))
    }

    private func drag(_ from: CGPoint, _ to: CGPoint) throws {
        canvas.mouseDown(with: try event(.leftMouseDown, from))
        canvas.mouseDragged(with: try event(.leftMouseDragged, to))
        canvas.mouseUp(with: try event(.leftMouseUp, to))
    }

    private func event(_ type: NSEvent.EventType, _ point: CGPoint) throws -> NSEvent {
        try XCTUnwrap(NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
    }

    private func saveSnapshot(_ name: String) {
        guard
            let folder = ProcessInfo.processInfo.environment["SNIP_SNAPSHOTS"],
            let bitmap = canvas.bitmapImageRepForCachingDisplay(in: canvas.bounds)
        else { return }

        canvas.cacheDisplay(in: canvas.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?
            .write(to: URL(fileURLWithPath: folder).appending(path: "\(name).png"))
    }

    private func blankPNG(width: Int, height: Int) throws -> Data {
        let bitmap = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))

        return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    }
}
