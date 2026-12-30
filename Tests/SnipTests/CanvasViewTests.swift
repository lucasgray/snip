import AppKit
import SnipCore
import XCTest

@testable import Snip

final class CanvasViewTests: XCTestCase {
    private var window: NSWindow!
    private var canvas: CanvasView!

    override func setUpWithError() throws {
        Motion.isReduced = { true }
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

    func testExtraLinesGrowTheBubbleAwayFromItsTip() throws {
        canvas.select(tool: .text)
        try click(CGPoint(x: 200, y: 60))
        try type("Make this bigger")
        let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
        editor.insertNewlineIgnoringFieldEditor(nil)
        try type("and move it up")
        editor.insertNewlineIgnoringFieldEditor(nil)
        try type("please")
        saveSnapshot("lines-typing")

        let png = try XCTUnwrap(canvas.png())
        let bubble = try XCTUnwrap(canvas.history.items.first)
        XCTAssertEqual(bubble.text, "Make this bigger\nand move it up\nplease")
        XCTAssertGreaterThan(Bubble(bubble).body.height, 70)
        XCTAssertGreaterThan(Bubble(bubble).body.minY, 60)

        save(png, "lines-export")
    }

    func testLongTextWrapsAtTheImageEdge() throws {
        canvas.select(tool: .text)
        try click(CGPoint(x: 300, y: 100))
        try type("This label is long enough that it has to wrap before it runs off the side")
        saveSnapshot("wrap-typing")
        XCTAssertEqual(try fieldLineCount(), try bubbleLineCount())

        let png = try XCTUnwrap(canvas.png())
        let bubble = try XCTUnwrap(canvas.history.items.first)
        XCTAssertFalse(bubble.text.contains("\n"))
        XCTAssertLessThanOrEqual(Bubble(bubble).body.maxX, 600)
        XCTAssertGreaterThan(Bubble(bubble).body.height, 60)
        XCTAssertEqual(try size(of: png), CGSize(width: 600, height: 400))
        save(png, "wrap-export")
    }

    func testCanvasGrowsWhenABubbleRunsOutOfRoomAndShrinksOnUndo() throws {
        canvas.select(tool: .text)
        try click(CGPoint(x: 560, y: 250))
        try type(String(repeating: "Keep going past the top edge. ", count: 9))
        saveSnapshot("grow-typing")
        XCTAssertEqual(try fieldLineCount(), try bubbleLineCount())

        let png = try XCTUnwrap(canvas.png())
        let bubble = try XCTUnwrap(canvas.history.items.first)
        XCTAssertEqual(bubble.end, CGPoint(x: 560, y: 250))
        XCTAssertGreaterThan(Bubble(bubble).body.minY, 250)
        XCTAssertGreaterThan(Bubble(bubble).body.maxY, 400)
        XCTAssertEqual(try size(of: png).width, 600)
        XCTAssertGreaterThanOrEqual(try size(of: png).height, Bubble(bubble).body.maxY)
        save(png, "grow-export")

        canvas.undo(nil)
        XCTAssertEqual(try size(of: XCTUnwrap(canvas.png())), CGSize(width: 600, height: 400))
    }

    func testDraggingABubblesSideReflowsItsText() throws {
        canvas.select(tool: .text)
        try click(CGPoint(x: 150, y: 100))
        try type("Resize me and the words flow again")
        XCTAssertNotNil(canvas.png())
        let original = try XCTUnwrap(canvas.history.items.first)
        let body = Bubble(original).body

        try drag(CGPoint(x: body.maxX, y: body.midY), CGPoint(x: body.maxX - 170, y: body.midY))
        let narrow = try XCTUnwrap(canvas.history.items.first)
        XCTAssertEqual(Bubble(narrow).body.maxX, body.maxX - 170, accuracy: 0.5)
        XCTAssertEqual(Bubble(narrow).body.minX, body.minX, accuracy: 0.5)
        XCTAssertEqual(Bubble(narrow).body.minY, body.minY, accuracy: 0.5)
        XCTAssertGreaterThan(Bubble(narrow).body.height, body.height + 30)
        XCTAssertEqual(narrow.text, original.text)
        XCTAssertEqual(narrow.end, original.end)
        saveSnapshot("resize-narrow")

        let left = Bubble(narrow).body
        try drag(CGPoint(x: left.minX, y: left.midY), CGPoint(x: left.minX - 60, y: left.midY))
        let wide = try XCTUnwrap(canvas.history.items.first)
        XCTAssertEqual(Bubble(wide).body.minX, left.minX - 60, accuracy: 0.5)
        XCTAssertEqual(Bubble(wide).body.maxX, left.maxX, accuracy: 0.5)
        XCTAssertLessThanOrEqual(Bubble(wide).body.height, left.height)

        canvas.undo(nil)
        canvas.undo(nil)
        XCTAssertEqual(canvas.history.items, [original])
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

    func testBubblesAndUndoEaseInOver200Milliseconds() throws {
        var time = 0.0
        let realNow = Motion.now
        Motion.now = { time }
        Motion.isReduced = { false }
        defer { Motion.now = realNow }

        canvas.select(tool: .text)
        try click(CGPoint(x: 200, y: 100))
        XCTAssertEqual(inkedPixels(), 0)
        time = 0.05
        let early = inkedPixels()
        saveSnapshot("motion-early")
        time = 0.1
        let middle = inkedPixels()
        time = 0.2
        let settled = inkedPixels()
        XCTAssertGreaterThan(early, 0)
        XCTAssertGreaterThan(middle, early)
        XCTAssertGreaterThan(settled, middle)

        try type("Hi")
        XCTAssertNotNil(canvas.png())
        XCTAssertEqual(canvas.history.items.count, 1)
        let committed = inkedPixels()

        canvas.undo(nil)
        XCTAssertTrue(canvas.history.items.isEmpty)
        time = 0.3
        saveSnapshot("motion-undo")
        XCTAssertLessThan(inkedPixels(), committed)
        XCTAssertGreaterThan(inkedPixels(), 0)
        time = 0.4
        XCTAssertEqual(inkedPixels(), 0)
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

    private func fieldLineCount() throws -> Int {
        let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
        let layout = try XCTUnwrap(editor.layoutManager)
        layout.ensureLayout(for: try XCTUnwrap(editor.textContainer))
        var count = 0
        layout.enumerateLineFragments(forGlyphRange: NSRange(location: 0, length: layout.numberOfGlyphs)) { _, _, _, _, _ in
            count += 1
        }

        return count
    }

    private func bubbleLineCount() throws -> Int {
        let bubble = try XCTUnwrap(canvas.typing)
        var oneLine = bubble
        oneLine.text = "A"

        return Int((Bubble(bubble).textRect.height / Bubble(oneLine).textRect.height).rounded())
    }

    private func size(of png: Data) throws -> CGSize {
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: png))

        return CGSize(width: bitmap.pixelsWide, height: bitmap.pixelsHigh)
    }

    private func save(_ png: Data, _ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["SNIP_SNAPSHOTS"] else { return }

        try? png.write(to: URL(fileURLWithPath: folder).appending(path: "\(name).png"))
    }

    private func inkedPixels() -> Int {
        guard let bitmap = canvas.bitmapImageRepForCachingDisplay(in: canvas.bounds) else { return 0 }

        canvas.cacheDisplay(in: canvas.bounds, to: bitmap)
        var count = 0

        for x in stride(from: 4, to: bitmap.pixelsWide - 4, by: 3) {
            for y in stride(from: 4, to: bitmap.pixelsHigh - 4, by: 3) {
                if let color = bitmap.colorAt(x: x, y: y), color.alphaComponent > 0.05 { count += 1 }
            }
        }

        return count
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
