import AppKit
import XCTest

/// The fixes of PR 26's review (phase 22), driven as the user would:
/// Tab Overview's ⌘⌫ then Return (F44), two pictures switched between (F38)
/// and an Illustrator SVG (F38). A drop into an empty Pinned (F40) has no UI
/// test: XCUITest's drags do nothing on this Mac (RISKS Q50). Typing avoids
/// letters: XCUITest drops them while a non-Latin keyboard layout is active
/// (`UITestData`).
class Phase22UITests: XCTestCase, ThemedUITest {
    class var appearance: String { "light" }

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func waitForValue(_ element: Any, _ predicate: String, timeout: TimeInterval = 10) {
        expectation(for: NSPredicate(format: predicate), evaluatedWith: element)
        waitForExpectations(timeout: timeout)
    }

    @MainActor
    private func treeRow(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name))
            .matching(NSPredicate(format: "identifier IN {'tree-folder', 'tree-file'}")).firstMatch
    }

    /// F44: ⌘⌫ closes the highlighted tab; the next Return opens its
    /// neighbour, never the closed tab again from History.
    @MainActor
    func testReturnAfterClosingATabInTabOverviewDoesNotOpenItAgain() throws {
        let data = try UITestData(projects: ["ui-overview"])
        let app = data.app(sessions: 3, windowSize: "1500x800", appearance: Self.appearance)
        app.launch()
        XCTAssertTrue(app.windows["AIDesk"].waitForExistence(timeout: 10))
        let tabs = app.buttons.matching(identifier: "tab")
        waitForValue(tabs, "count == 3")
        waitForValue(app.staticTexts["runtime.live-runs"], "value == '3'")

        app.choose("Show Tab Overview", inMenu: "Window")
        let filter = app.element("tab-overview-filter")
        XCTAssertTrue(filter.waitForExistence(timeout: 5), "Tab Overview did not open")
        filter.click()
        // The first tab is highlighted; ⌘⌫ asks first, as the session runs.
        filter.typeKey(.delete, modifierFlags: .command)
        // The alert's own Close: the sheet's ✕ is labelled Close too.
        let close = app.buttons.matching(
            NSPredicate(format: "label == 'Close' AND identifier != 'tab-overview-close'")
        ).firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5), "⌘⌫ did not ask to close the live session")
        close.click()
        waitForValue(tabs, "count == 2", timeout: 15)
        let left = Set((0..<tabs.count).map { tabs.element(boundBy: $0).label })
        XCTAssertTrue(app.element("tab-overview").exists, "the sheet closed with the tab")

        filter.click()
        filter.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(
            app.element("tab-overview").waitForNonExistence(timeout: 5), "Return did not open a tab")
        // Still two tabs, the same ones: the closed one stayed in History.
        sleep(1)
        XCTAssertEqual(tabs.count, 2, "Return opened the closed tab again")
        XCTAssertEqual(Set((0..<tabs.count).map { tabs.element(boundBy: $0).label }), left)
        app.terminate()
    }

    /// F38: two pictures open in tabs; going back to the first shows the
    /// first one, not the picture of the tab before.
    @MainActor
    func testSwitchingBetweenTwoPicturesShowsEachOne() throws {
        let data = try UITestData(projects: ["ui-pictures"])
        let folder = data.projectFolders[0]
        try Self.png(red: 1, blue: 0).write(to: folder.appending(path: "first.png"))
        try Self.png(red: 0, blue: 1).write(to: folder.appending(path: "second.png"))
        let app = data.app(appearance: Self.appearance, sidePanel: "files")
        app.launch()
        XCTAssertTrue(app.windows["AIDesk"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.element("files-panel").waitForExistence(timeout: 10))
        let picture = app.element("picture-view")

        for name in ["first.png", "second.png"] {
            let row = treeRow(app, name)
            XCTAssertTrue(row.waitForExistence(timeout: 5), "no row \(name)")
            row.click()
            XCTAssertTrue(picture.waitForExistence(timeout: 5))
            waitForValue(app.staticTexts["picture-info"], "value BEGINSWITH '64 × 64'")
        }
        XCTAssertEqual(try Self.colour(of: picture), "blue")
        let tabs = app.descendants(matching: .any).matching(identifier: "file-tab")
        waitForValue(tabs, "count == 2")
        tabs.matching(NSPredicate(format: "label == 'first.png'")).firstMatch.click()
        sleep(1)
        XCTAssertEqual(try Self.colour(of: picture), "red", "the first tab shows the other file's picture")
        tabs.matching(NSPredicate(format: "label == 'second.png'")).firstMatch.click()
        sleep(1)
        XCTAssertEqual(try Self.colour(of: picture), "blue")
        app.terminate()
    }

    /// F38: an SVG exported by Illustrator declares its namespaces as
    /// entities; its preview draws it.
    @MainActor
    func testAnIllustratorSVGIsDrawn() throws {
        let data = try UITestData(projects: ["ui-svg"])
        try data.write(
            """
            <?xml version="1.0" encoding="utf-8"?>
            <!-- Generator: Adobe Illustrator 27.0.0, SVG Export Plug-In . SVG Version: 6.00 Build 0)  -->
            <!DOCTYPE svg PUBLIC "-//W3C//DTD SVG 1.1//EN" "http://www.w3.org/Graphics/SVG/1.1/DTD/svg11.dtd" [
                <!ENTITY ns_extend "http://ns.adobe.com/Extensibility/1.0/">
                <!ENTITY ns_ai "http://ns.adobe.com/AdobeIllustrator/10.0/">
                <!ENTITY ns_graphs "http://ns.adobe.com/Graphs/1.0/">
            ]>
            <svg version="1.1" xmlns:x="&ns_extend;" xmlns:i="&ns_ai;" xmlns:graph="&ns_graphs;"
                xmlns="http://www.w3.org/2000/svg" width="120px" height="80px" viewBox="0 0 120 80">
            <rect x="10" y="10" width="100" height="60" fill="#3366cc"/>
            </svg>
            """, to: "logo.svg")
        let app = data.app(appearance: Self.appearance, sidePanel: "files")
        app.launch()
        XCTAssertTrue(app.windows["AIDesk"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.element("files-panel").waitForExistence(timeout: 10))
        let row = treeRow(app, "logo.svg")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.click()
        let mode = app.element("svg-mode")
        XCTAssertTrue(mode.waitForExistence(timeout: 5), "the SVG has no view modes")
        mode.radioButtons["Preview"].click()
        XCTAssertTrue(app.element("svg-preview").waitForExistence(timeout: 5))
        waitForValue(app.staticTexts["picture-info"], "value BEGINSWITH '120 × 80'")
        let refused = app.staticTexts.matching(NSPredicate(format: "value CONTAINS 'not a valid SVG'")).firstMatch
        XCTAssertFalse(refused.exists, "the Illustrator SVG was refused")
        app.terminate()
    }

    // MARK: Pictures

    /// A 64 × 64 PNG of one colour.
    private static func png(red: CGFloat, blue: CGFloat) throws -> Data {
        let rep = try XCTUnwrap(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 64, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        for x in 0..<64 {
            for y in 0..<64 { rep.setColor(NSColor(deviceRed: red, green: 0, blue: blue, alpha: 1), atX: x, y: y) }
        }
        return try XCTUnwrap(rep.representation(using: .png, properties: [:]))
    }

    /// "red" or "blue": the colour at the middle of the element, where the
    /// picture is drawn at Fit (a 64-pixel picture is never enlarged).
    @MainActor
    private static func colour(of element: XCUIElement) throws -> String {
        let image = element.screenshot().image
        let cg = try XCTUnwrap(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let rep = NSBitmapImageRep(cgImage: cg)
        let colour = try XCTUnwrap(rep.colorAt(x: rep.pixelsWide / 2, y: rep.pixelsHigh / 2))
            .usingColorSpace(.deviceRGB)
        let (red, blue) = (colour?.redComponent ?? 0, colour?.blueComponent ?? 0)
        if red > 0.6, blue < 0.4 { return "red" }
        if blue > 0.6, red < 0.4 { return "blue" }
        return "neither (red \(red), blue \(blue))"
    }
}

final class Phase22UITestsDark: Phase22UITests {
    override class var appearance: String { "dark" }
}
