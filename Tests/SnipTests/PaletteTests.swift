import AppKit
import SnipCore
import XCTest

@testable import Snip

final class PaletteTests: XCTestCase {
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        Motion.isReduced = { true }
        suite = "snip-tests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    func testStartsNeonWithPinkFirst() {
        XCTAssertEqual(Palette(defaults: defaults).inks, Palette.neon)
        XCTAssertEqual(Palette(defaults: defaults).inks.first, .pink)
    }

    func testEditsAreRemembered() throws {
        let teal = try XCTUnwrap(Ink(NSColor(srgbRed: 0, green: 0.5, blue: 0.5, alpha: 1)))
        var palette = Palette(defaults: defaults)
        palette.change(at: 1, to: teal)
        palette.makeDefault(at: 2)
        palette.remove(at: 4)

        XCTAssertEqual(Palette(defaults: defaults).inks, [.purple, .pink, teal, .lime])

        palette.reset()
        XCTAssertEqual(Palette(defaults: defaults).inks, Palette.neon)
    }

    func testKeepsBetweenOneAndNineColors() {
        var palette = Palette(defaults: defaults)
        while palette.add() != nil {}
        XCTAssertEqual(palette.inks.count, Palette.limit)

        for _ in 0..<20 { palette.remove(at: 0) }
        XCTAssertEqual(palette.inks.count, 1)
    }

    func testUnreadableSavedPaletteFallsBackToNeon() {
        defaults.set(Data("nope".utf8), forKey: "palette")

        XCTAssertEqual(Palette(defaults: defaults).inks, Palette.neon)
    }

    func testLabelTextStaysReadable() throws {
        XCTAssertEqual(Ink.pink.textColor, .white)
        XCTAssertEqual(Ink.purple.textColor, .white)
        XCTAssertEqual(Ink.yellow.textColor, Ink.offBlack)
        XCTAssertEqual(try XCTUnwrap(Ink(.black)).textColor, .white)
        XCTAssertEqual(try XCTUnwrap(Ink(.white)).textColor, Ink.offBlack)
    }

    func testAddingThenPickingAColorSelectsIt() throws {
        let bar = PaletteBar(palette: Palette(defaults: defaults))
        var picked: [Ink] = []
        bar.onSelect = { picked.append($0) }
        bar.addInk()

        let panel = NSColorPanel.shared
        panel.color = NSColor(srgbRed: 0.2, green: 0.4, blue: 0.6, alpha: 1)
        bar.pickerChanged(panel)
        bar.closePicker()

        XCTAssertEqual(bar.palette.inks.count, 6)
        XCTAssertEqual(picked.last?.hex, "#336699")
        XCTAssertEqual(Palette(defaults: defaults).inks.last?.hex, "#336699")
    }
}
