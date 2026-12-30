import AppKit
import XCTest

@testable import SnipCore

final class SnipCoreTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "snip-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    func testRunningSessionsComeFirstAndDeadOnesAreClosed() throws {
        let worktree = try makeWorktree("signup-fix", branch: "claude/signup-fix")
        let now = Date()
        try write(["pid": 1, "sessionId": "a", "cwd": worktree, "status": "busy"], to: "running/1.json")
        try write(["pid": 2, "sessionId": "b", "cwd": worktree, "status": "idle"], to: "running/2.json")
        try writeDesktop("a", title: "Signup fix", cwd: worktree, at: now.addingTimeInterval(-900))
        try writeDesktop("b", title: "Crashed", cwd: worktree, at: now)
        try writeDesktop("c", title: "Archived", cwd: worktree, at: now, isArchived: true)
        try writeDesktop("d", title: "Deleted folder", cwd: "/nowhere/at/all", at: now)

        let targets = store(alive: [1]).targets(now: now)

        XCTAssertEqual(targets.map(\.sessionId), ["a", "b"])
        XCTAssertEqual(targets.map(\.isRunning), [true, false])
        XCTAssertEqual(targets[0].title, "Signup fix")
        XCTAssertTrue(targets[0].isBusy)
        XCTAssertEqual(targets[0].worktree, "signup-fix")
        XCTAssertEqual(targets[0].branch, "claude/signup-fix")
    }

    func testUnreadableRecordsAreSkipped() throws {
        try FileManager.default.createDirectory(at: root.appending(path: "running"), withIntermediateDirectories: true)
        try Data("nope".utf8).write(to: root.appending(path: "running/1.json"))

        XCTAssertEqual(store(alive: [1]).targets(), [])
    }

    func testSearchMatchesEveryWordAcrossFields() {
        let target = Target(
            sessionId: "a", title: "Mobile layout", folder: "/x/badge-wrap", branch: "claude/badge",
            isRunning: true, isBusy: false, lastActivity: Date()
        )

        XCTAssertTrue(target.matches("mobile WRAP"))
        XCTAssertTrue(target.matches(""))
        XCTAssertFalse(target.matches("mobile portal"))
    }

    func testInboxWritesAMessageAndCanWithdrawItOnce() throws {
        let inbox = Inbox(root: root)
        let image = try inbox.saveShot(Data([1, 2, 3]))
        let receipt = try inbox.send(image: image, note: "Fix this", to: "session")

        let files = try FileManager.default.contentsOfDirectory(
            at: root.appending(path: "inbox/session"), includingPropertiesForKeys: nil
        )
        let message = try JSONDecoder().decode(Inbox.Message.self, from: Data(contentsOf: files[0]))

        XCTAssertEqual(message, Inbox.Message(image: image.path, note: "Fix this"))
        XCTAssertFalse(receipt.isPickedUp)
        XCTAssertTrue(receipt.withdraw())
        XCTAssertFalse(receipt.withdraw())
    }

    func testOldShotsAreRemoved() throws {
        let inbox = Inbox(root: root)
        let image = try inbox.saveShot(Data([1]))

        inbox.removeShots(olderThan: Date().addingTimeInterval(-60))
        XCTAssertTrue(FileManager.default.fileExists(atPath: image.path))

        inbox.removeShots(olderThan: Date().addingTimeInterval(60))
        XCTAssertFalse(FileManager.default.fileExists(atPath: image.path))
    }

    func testPromptWithAndWithoutANote() {
        XCTAssertEqual(Inbox.prompt(image: "/a.png", note: " Hi \n"), "Hi\n\nScreenshot: /a.png")
        XCTAssertEqual(Inbox.prompt(image: "/a.png", note: "  "), "Screenshot: /a.png")
    }

    func testHistoryIgnoresClicksAndRedoes() {
        var history = AnnotationHistory()
        history.add(Annotation(tool: .box, ink: .pink, start: .zero, end: .zero))
        XCTAssertTrue(history.items.isEmpty)

        history.add(Annotation(tool: .box, ink: .pink, start: .zero, end: CGPoint(x: 20, y: 20)))
        history.undo()
        XCTAssertTrue(history.items.isEmpty)

        history.redo()
        XCTAssertEqual(history.items.count, 1)
    }

    func testMovingABubbleCanBeUndone() {
        var history = AnnotationHistory()
        var bubble = Annotation(
            tool: .text, ink: .pink, start: CGPoint(x: 50, y: 50), end: CGPoint(x: 20, y: 10), text: "Hi"
        )
        history.add(bubble)
        bubble.end = CGPoint(x: 90, y: 5)
        history.replace(at: 0, with: bubble)
        XCTAssertEqual(history.items[0].end, CGPoint(x: 90, y: 5))

        history.undo()
        XCTAssertEqual(history.items[0].end, CGPoint(x: 20, y: 10))

        history.redo()
        XCTAssertEqual(history.items[0].end, CGPoint(x: 90, y: 5))
    }

    func testBubbleTipAndBodyAreGrabbedSeparately() {
        let size = CGSize(width: 800, height: 500)
        let bubble = Annotation(
            tool: .text, ink: .pink, start: CGPoint(x: 100, y: 200), end: CGPoint(x: 60, y: 100), text: "Move this"
        )

        XCTAssertEqual(bubble.grip(at: CGPoint(x: 64, y: 104)), .end)
        XCTAssertEqual(bubble.grip(at: CGPoint(x: 120, y: 200)), .whole)
        XCTAssertNil(bubble.grip(at: CGPoint(x: 400, y: 20)))

        let moved = bubble.moved(.whole, by: CGVector(dx: 30, dy: 10), in: CGRect(origin: .zero, size: size))
        XCTAssertEqual(moved.start, CGPoint(x: 130, y: 210))
        XCTAssertEqual(moved.end, bubble.end)
    }

    func testArrowsMoveWholeOrByEitherEnd() {
        let size = CGSize(width: 800, height: 500)
        let arrow = Annotation(tool: .arrow, ink: .pink, start: CGPoint(x: 100, y: 100), end: CGPoint(x: 300, y: 100))

        XCTAssertEqual(arrow.grip(at: CGPoint(x: 102, y: 101)), .start)
        XCTAssertEqual(arrow.grip(at: CGPoint(x: 298, y: 101)), .end)
        XCTAssertEqual(arrow.grip(at: CGPoint(x: 200, y: 105)), .whole)
        XCTAssertNil(arrow.grip(at: CGPoint(x: 200, y: 130)))

        let moved = arrow.moved(.whole, by: CGVector(dx: 10, dy: -20), in: CGRect(origin: .zero, size: size))
        XCTAssertEqual(moved.start, CGPoint(x: 110, y: 80))
        XCTAssertEqual(moved.end, CGPoint(x: 310, y: 80))
    }

    func testBoxesResizeFromCornersAndLeaveTheInsideFree() {
        let size = CGSize(width: 800, height: 500)
        let box = Annotation(tool: .box, ink: .pink, start: CGPoint(x: 100, y: 300), end: CGPoint(x: 300, y: 100))

        XCTAssertEqual(box.grip(at: CGPoint(x: 100, y: 100)), .startXEndY)
        XCTAssertEqual(box.grip(at: CGPoint(x: 200, y: 300)), .whole)
        XCTAssertNil(box.grip(at: CGPoint(x: 200, y: 200)))

        let resized = box.moved(.startXEndY, by: CGVector(dx: -20, dy: -30), in: CGRect(origin: .zero, size: size))
        XCTAssertEqual(resized.start, CGPoint(x: 80, y: 300))
        XCTAssertEqual(resized.end, CGPoint(x: 300, y: 70))
    }

    func testBubblesStayInsideTheImage() {
        let size = CGSize(width: 400, height: 300)

        for corner in [CGPoint(x: 0, y: 0), CGPoint(x: 400, y: 300), CGPoint(x: 400, y: 0)] {
            let bubble = Annotation(
                tool: .text, ink: .pink, start: Bubble.textStart(pointingAt: corner, in: CGRect(origin: .zero, size: size)), end: corner, text: "Make this bigger"
            )
            let fitted = Bubble.fitted(bubble, in: CGRect(origin: .zero, size: size))

            XCTAssertTrue(CGRect(origin: .zero, size: size).contains(Bubble(fitted).body))
            XCTAssertEqual(fitted.end, corner)
        }
    }

    func testStrikeSnapsOnlyWhenNearlyLevel() {
        let start = CGPoint(x: 0, y: 10)

        XCTAssertEqual(Renderer.strikeEnd(from: start, to: CGPoint(x: 100, y: 15)).y, 10)
        XCTAssertEqual(Renderer.strikeEnd(from: start, to: CGPoint(x: 100, y: 90)).y, 90)
    }

    func testExportKeepsPixelSizeAndDrawsAtTheRightPlace() throws {
        let image = try whiteImage(width: 400, height: 200)
        let strike = Annotation(tool: .strike, ink: .pink, start: CGPoint(x: 10, y: 80), end: CGPoint(x: 190, y: 80))

        let png = try XCTUnwrap(Renderer.png(image: image, scale: 2, annotations: [strike]))
        let output = try XCTUnwrap(NSBitmapImageRep(data: png))

        XCTAssertEqual(output.pixelsWide, 400)
        XCTAssertEqual(output.pixelsHigh, 200)
        XCTAssertLessThan(try XCTUnwrap(output.colorAt(x: 200, y: 40)).greenComponent, 0.4)
        XCTAssertGreaterThan(try XCTUnwrap(output.colorAt(x: 200, y: 160)).greenComponent, 0.9)
    }

    private func store(alive: Set<Int32>) -> SessionStore {
        SessionStore(
            runningFolder: root.appending(path: "running"),
            desktopFolder: root.appending(path: "desktop"),
            isAlive: alive.contains
        )
    }

    private func write(_ object: [String: Any], to path: String) throws {
        let file = root.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: object).write(to: file)
    }

    private func writeDesktop(_ id: String, title: String, cwd: String, at date: Date, isArchived: Bool = false) throws {
        try write([
            "cliSessionId": id, "title": title, "cwd": cwd, "isArchived": isArchived,
            "lastActivityAt": date.timeIntervalSince1970 * 1000,
        ], to: "desktop/x/y/local_\(id).json")
    }

    private func makeWorktree(_ name: String, branch: String) throws -> String {
        let folder = root.appending(path: name)
        let git = root.appending(path: "git/\(name)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: git, withIntermediateDirectories: true)
        try "gitdir: \(git.path)\n".write(to: folder.appending(path: ".git"), atomically: true, encoding: .utf8)
        try "ref: refs/heads/\(branch)\n".write(to: git.appending(path: "HEAD"), atomically: true, encoding: .utf8)

        return folder.path
    }

    private func whiteImage(width: Int, height: Int) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(.white)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))

        return try XCTUnwrap(context.makeImage())
    }
}
