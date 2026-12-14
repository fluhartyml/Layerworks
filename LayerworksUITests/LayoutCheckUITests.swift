//
//  LayoutCheckUITests.swift
//  LayerworksUITests
//
//  Created by Claude on 12/1/26.
//

import XCTest

// REM: 2026-12-01 16:39 HIS STANDING RULE (via Grok): before any toolbar or layout commit, check
// the Mac, iPad, iPhone 16e and iPhone Duo, portrait and landscape; if any gets worse, don't
// commit. This test is the machinery for the iOS half: it opens a new picture, turns the device
// each way and, for every orientation, checks that nothing covers the canvas and that the tools
// are on screen. A screenshot of each is kept in the result bundle, and written to the folder in
// the LW_SHOT_DIR environment variable when it is set (TEST_RUNNER_LW_SHOT_DIR on the command line).

final class LayoutCheckUITests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    @MainActor
    func testLayoutEveryOrientation() throws {
        #if os(iOS)
        let app = XCUIApplication()
        app.launch()
        openNewPicture(app)
        let canvas = app.descendants(matching: .any)["Canvas"].firstMatch
        let opened = canvas.waitForExistence(timeout: 40)
        if !opened, let dir = ProcessInfo.processInfo.environment["LW_SHOT_DIR"] {
            // Leave evidence of what was on screen instead of only a failed line.
            try? app.debugDescription.write(to: URL(fileURLWithPath: dir).appendingPathComponent("no-canvas-tree.txt"),
                                            atomically: true, encoding: .utf8)
            try? XCUIScreen.main.screenshot().pngRepresentation
                .write(to: URL(fileURLWithPath: dir).appendingPathComponent("no-canvas.png"))
        }
        XCTAssertTrue(opened, "a new picture shows its canvas")
        guard opened else { return }

        for (name, orientation) in [("portrait", UIDeviceOrientation.portrait),
                                    ("landscape", UIDeviceOrientation.landscapeLeft)] {
            XCUIDevice.shared.orientation = orientation
            sleep(2)
            let window = app.windows.firstMatch.frame
            let pen = app.buttons["Pen"].firstMatch
            var report = "\(name): window \(window) canvas \(canvas.frame)"
            report += " pen \(pen.exists ? "\(pen.frame) hittable=\(pen.isHittable)" : "in overflow")"
            for tool in ["Eraser", "Paint Bucket", "Selection", "Move", "Eyedropper"] {
                let b = app.buttons[tool].firstMatch
                report += " | \(tool) \(b.exists && b.isHittable ? "\(b.frame)" : "hidden")"
            }
            let inspector = app.descendants(matching: .any)["Current tool"].firstMatch
            report += " | inspector \(inspector.exists ? "\(inspector.frame)" : "closed")"
            print("LAYOUT CHECK \(report)")

            XCTAssertTrue(canvas.isHittable, "\(name): the canvas can be reached")
            XCTAssertTrue(pen.exists && pen.isHittable, "\(name): the Pen tool is on screen")
            XCTAssertGreaterThan(canvas.frame.height, 0, "\(name): the canvas has height")

            let shot = XCUIScreen.main.screenshot()
            let attachment = XCTAttachment(screenshot: shot)
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
            if let dir = ProcessInfo.processInfo.environment["LW_SHOT_DIR"] {
                let device = UIDevice.current.name.replacingOccurrences(of: " ", with: "-")
                try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir)
                    .appendingPathComponent("\(device)-\(name).png"))
                try? report.write(to: URL(fileURLWithPath: dir)
                    .appendingPathComponent("\(device)-\(name).txt"), atomically: true, encoding: .utf8)
            }
        }
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        checkUprightPhoneBottom(app, canvas: canvas)
        checkExportSheetFits(app)
        #endif
    }

    #if os(iOS)
    // REM: 2026-12-02 13:5x HIS WORD: "its like talking to a dead horse. i tell you something is
    // wrong with the 16e you fix it and then the next day its all fucked up again". Every bug he
    // finds on the 16e becomes a line here, so the commit gate catches it coming back.
    // TestFlight build 27, 16e, 13:13: "the sheet is bunched up" — Export ran off both sides
    // ("xport", "ormat"). The sheet's labels and buttons must sit inside the window.
    @MainActor
    private func checkExportSheetFits(_ app: XCUIApplication) {
        var export = app.buttons["Export"].firstMatch
        if !(export.waitForExistence(timeout: 5) && export.isHittable) {
            // The Duo's side rail keeps Export in Apple's toolbar overflow ("More").
            let more = app.buttons["More"].firstMatch
            if more.exists && more.isHittable {
                more.tap()
                export = app.descendants(matching: .any)["Export"].firstMatch
                _ = export.waitForExistence(timeout: 5)
            }
        }
        guard export.exists, export.isHittable else {
            XCTFail("the Export button can be reached"); return
        }
        export.tap()
        let format = app.descendants(matching: .any)["Format"].firstMatch
        XCTAssertTrue(format.waitForExistence(timeout: 10), "the Export sheet opens")
        sleep(1)
        let window = app.windows.firstMatch.frame
        let cancel = app.buttons["Cancel"].firstMatch
        let confirm = app.buttons["Export…"].firstMatch
        for (name, element) in [("Format", format), ("Cancel", cancel), ("Export…", confirm)] {
            XCTAssertTrue(element.exists, "Export sheet: \(name) is there")
            let f = element.frame
            XCTAssertTrue(f.minX >= window.minX - 0.5 && f.maxX <= window.maxX + 0.5,
                          "Export sheet: \(name) \(f) fits the window \(window)")
        }
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "export-sheet"
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["LW_SHOT_DIR"] {
            let device = UIDevice.current.name.replacingOccurrences(of: " ", with: "-")
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(device)-export.png"))
        }
        if cancel.exists { cancel.tap() }
    }
    #endif

    #if os(iOS)
    // REM: 2026-12-02 his 16e reports (via Grok 14:00 / 14:02). 13:58: the Tool and Layer lines
    // stacked above Layers / History "can be vertical like two book spines" → on the upright
    // iPhone they live in the navigation subtitle. 13:59 TestFlight 27: "Even worse at the
    // bottom" — two tool rows, a zoom row and a cut-off "Opened a 1024 × 1024 canv…" status line
    // under the canvas. None of these may come back under the canvas on the upright 16e.
    @MainActor
    private func checkUprightPhoneBottom(_ app: XCUIApplication, canvas: XCUIElement) {
        guard UIDevice.current.userInterfaceIdiom == .phone,
              !UIDevice.current.name.localizedCaseInsensitiveContains("Duo") else { return }
        XCTAssertFalse(app.descendants(matching: .any)["Current tool"].firstMatch.exists,
                       "16e upright: no Tool row above Layers / History")
        XCTAssertFalse(app.descendants(matching: .any)["Selected layer"].firstMatch.exists,
                       "16e upright: no Layer row above Layers / History")
        let subtitle = app.staticTexts.matching(NSPredicate(format: "label CONTAINS ' · '")).firstMatch
        XCTAssertTrue(subtitle.exists, "16e upright: tool and layer names show in the subtitle")
        let status = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Opened a'")).firstMatch
        XCTAssertFalse(status.exists && status.isHittable, "16e upright: no status line under the canvas")
        // REM: Amber 04.003 / 04.004 (Michael Dec 13, locked): the zoom row and the "More Tools" ellipsis menu are gone (pinch and
        // double tap zoom). The bottom bar is plainly named Layers, History, Size and Export, under the tools.
        let pen = app.buttons["Pen"].firstMatch
        XCTAssertFalse(app.buttons["More Tools"].firstMatch.exists, "16e upright: no \u{201C}\u{2026}\u{201D} More Tools menu")
        XCTAssertFalse(app.buttons["Zoom Out"].firstMatch.exists, "16e upright: no zoom row under the canvas")
        for name in ["Layers", "History", "Size", "Export"] {
            let button = app.buttons[name].firstMatch
            XCTAssertTrue(button.exists && button.isHittable, "16e upright: the \(name) button is on the bottom bar")
            if button.exists && pen.exists {
                XCTAssertGreaterThanOrEqual(button.frame.minY, pen.frame.maxY - 1, "16e upright: \(name) \(button.frame) sits under the tools \(pen.frame)")
                XCTAssertGreaterThanOrEqual(button.frame.height, 43, "16e upright: \(name) is a 44 pt target")
            }
        }
        // 14:24 / 14:26 HIS RULINGS: no wasted gray; with the floating preview on (it starts on
        // on phones), the canvas fills the width.
        // The floating preview also answers to "Canvas": measure the widest match.
        let window = app.windows.firstMatch.frame
        let canvases = app.descendants(matching: .any).matching(identifier: "Canvas").allElementsBoundByIndex
        let widest = canvases.map(\.frame.width).max() ?? 0
        XCTAssertGreaterThanOrEqual(widest, window.width - 40,
                                    "16e upright: the canvas (\(widest) pt wide) fills the width \(window)")
        // 14:05 HIS WORD: "I hate truncated sentences".
        let cut = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH '…' OR label ENDSWITH '...'")).firstMatch
        XCTAssertFalse(cut.exists, "16e upright: a sentence is cut off: \(cut.exists ? cut.label : "")")
        let shot = XCUIScreen.main.screenshot()
        if let dir = ProcessInfo.processInfo.environment["LW_SHOT_DIR"] {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("16e-upright-names.png"))
        }

        // Each bottom-bar button opens Apple's standard sheet with its own Done.
        for (name, inside) in [("Layers", "Add Layer"), ("History", ""), ("Size", "Apply Size"), ("Tools", "")] {
            let opener = name == "Tools" ? app.buttons["All Tools"].firstMatch : app.buttons[name].firstMatch
            guard opener.exists, opener.isHittable else { XCTFail("the \(name) button can be tapped"); continue }
            opener.tap()
            XCTAssertTrue(app.navigationBars[name].firstMatch.waitForExistence(timeout: 8), "\(name) opens a sheet titled \(name)")
            if !inside.isEmpty { XCTAssertTrue(app.buttons[inside].firstMatch.waitForExistence(timeout: 5), "\(name) sheet shows \(inside)") }
            if let dir = ProcessInfo.processInfo.environment["LW_SHOT_DIR"] {
                try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("16e-sheet-\(name).png"))
            }
            let done = app.buttons["Done"].firstMatch
            XCTAssertTrue(done.waitForExistence(timeout: 5), "\(name) sheet has Done")
            done.tap()
            XCTAssertTrue(app.buttons["Export"].firstMatch.waitForExistence(timeout: 8), "back at the editor after \(name)")
        }
    }

    /// Apple's document launch screen: its Create Document button makes a new picture.
    @MainActor
    private func openNewPicture(_ app: XCUIApplication) {
        // The launch screen can ignore a tap that lands while it is still settling: retry.
        let create = app.buttons["Create Document"].firstMatch
        let canvas = app.descendants(matching: .any)["Canvas"].firstMatch
        for _ in 0..<3 where create.waitForExistence(timeout: 10) {
            sleep(2)
            create.tap()
            if canvas.waitForExistence(timeout: 15) { return }
        }
        if canvas.exists { return }
        let newDoc = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Create'")).firstMatch
        if newDoc.waitForExistence(timeout: 5) { newDoc.tap() }
    }
    #endif
}
