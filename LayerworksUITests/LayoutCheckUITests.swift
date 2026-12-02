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
        let export = app.buttons["Export"].firstMatch
        guard export.waitForExistence(timeout: 5), export.isHittable else {
            XCTFail("the Export button is on screen"); return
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
