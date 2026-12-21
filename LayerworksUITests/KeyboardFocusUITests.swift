//
//  KeyboardFocusUITests.swift
//  LayerworksUITests
//
//  Regression check for the iOS keyboard bug (App Review rejection of 1.0 (55), 2026-12-21):
//  tapping "Type here" (Text) or "Description" (Image Playground) in the tool settings made the
//  view jump, the cursor flash and vanish, and the software keyboard never stayed open.
//

import XCTest

#if os(iOS)
final class KeyboardFocusUITests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    @MainActor
    func testToolFieldsKeepKeyboardOpen() throws {
        let app = XCUIApplication()
        app.launch()
        XCUIDevice.shared.orientation = .portrait
        openNewPicture(app)
        XCTAssertTrue(app.descendants(matching: .any)["Canvas"].firstMatch.waitForExistence(timeout: 35), "New picture should open")
        sleep(2)
        note(app, "00-editor")

        check(app, tool: "Text", field: "Text", typed: "Hello", tag: "text")
        check(app, tool: "Image Playground", field: "Description", typed: "Hello", tag: "playground")
        check(app, tool: "Symbol", field: "Search symbols", typed: "star", tag: "symbol")
        check(app, tool: "Canvas", field: "Resolution", typed: "", tag: "resolution")
    }

    @MainActor
    private func check(_ app: XCUIApplication, tool: String, field name: String, typed: String, tag: String) {
        selectTool(app, tool)
        sleep(1)
        var f = findField(app, name)
        // Scroll the tool settings until the field is on screen.
        for _ in 0..<4 where f == nil || !(f!.isHittable) {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.75))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.45))
            start.press(forDuration: 0.05, thenDragTo: end)
            sleep(1)
            f = findField(app, name)
        }
        if tag == "playground", app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Image Playground needs Apple Intelligence")).firstMatch.exists {
            // The simulator has no Apple Intelligence, so the Description field isn't offered here.
            note(app, "\(tag)-00-unavailable-on-simulator", "KBD[playground] Description not offered: Apple Intelligence unavailable on simulator")
            return
        }
        guard let field = f, field.exists else {
            note(app, "\(tag)-00-no-field")
            XCTFail("\(tool): field \(name) not found")
            return
        }
        field.tap()
        let appeared = app.keyboards.firstMatch.waitForExistence(timeout: 5)
        sleep(2)
        let stayed = app.keyboards.firstMatch.exists
        let focused = (field.value(forKey: "hasKeyboardFocus") as? Bool) ?? false
        let msg = "KBD[\(tag)] appeared=\(appeared) stayedAfter2s=\(stayed) keyboards=\(app.keyboards.count) focused=\(focused) value=\(String(describing: field.value)) hittable=\(field.isHittable) frame=\(field.frame)"
        print(msg)
        note(app, "\(tag)-01-after-tap", msg)
        XCTAssertTrue(appeared, "\(tool): software keyboard should appear after tapping \(name)")
        XCTAssertTrue(stayed, "\(tool): software keyboard should stay open after tapping \(name)")
        if stayed && !typed.isEmpty {
            app.typeText(typed)
            sleep(1)
            let v = field.value as? String ?? ""
            let m2 = "KBD[\(tag)] afterTyping=\(v) keyboardStill=\(app.keyboards.firstMatch.exists)"
            print(m2)
            note(app, "\(tag)-02-typed", m2)
            XCTAssertTrue(v.contains(typed), "\(tool): \(name) should contain \(typed), got \(v)")
            XCTAssertTrue(app.keyboards.firstMatch.exists, "\(tool): keyboard should stay open while typing")
        } else if stayed {
            note(app, "\(tag)-02-numberpad")
        }
        let done = app.buttons["Done typing"].firstMatch
        if done.exists && done.isHittable { done.tap() }
        else if app.keyboards.firstMatch.exists {
            let ret = app.keyboards.buttons["Return"].firstMatch
            if ret.exists { ret.tap() }
        }
        sleep(1)
        // Clear text so the next check starts clean (Return on Text makes a layer).
    }

    @MainActor
    private func findField(_ app: XCUIApplication, _ name: String) -> XCUIElement? {
        let tf = app.textFields[name].firstMatch
        if tf.exists { return tf }
        let tv = app.textViews[name].firstMatch
        if tv.exists { return tv }
        let any = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == %@ OR label == %@", name, name))
        for e in any.allElementsBoundByIndex where e.elementType == .textField || e.elementType == .textView { return e }
        return nil
    }

    @MainActor
    private func selectTool(_ app: XCUIApplication, _ title: String) {
        // Close a leftover Tools sheet.
        if app.navigationBars["Tools"].firstMatch.exists { app.navigationBars["Tools"].buttons["Done"].firstMatch.tap(); sleep(1) }
        let direct = app.buttons[title].firstMatch
        if direct.exists && direct.isHittable {
            direct.tap()
            sleep(1)
            return
        }
        let all = app.buttons["All Tools"].firstMatch
        guard all.exists && all.isHittable else { XCTFail("Cannot reach \(title)"); return }
        all.tap()
        _ = app.navigationBars["Tools"].firstMatch.waitForExistence(timeout: 5)
        sleep(1)
        for _ in 0..<5 {
            let row = app.buttons.matching(NSPredicate(format: "label == %@", title)).allElementsBoundByIndex.first(where: { $0.isHittable })
            if let row { row.tap(); sleep(1); return }
            let cell = app.cells.containing(.staticText, identifier: title).firstMatch
            if cell.exists && cell.isHittable { cell.tap(); sleep(1); return }
            app.collectionViews.firstMatch.swipeUp()
            app.tables.firstMatch.exists ? app.tables.firstMatch.swipeUp() : ()
            sleep(1)
        }
        note(app, "could-not-select-\(title)")
        XCTFail("Could not select \(title)")
    }

    @MainActor
    private func openNewPicture(_ app: XCUIApplication) {
        let canvas = app.descendants(matching: .any)["Canvas"].firstMatch
        let matches = app.buttons.matching(NSPredicate(format: "label == 'Create Document'"))
        for _ in 0..<3 where matches.firstMatch.waitForExistence(timeout: 10) {
            sleep(2)
            let all = matches.allElementsBoundByIndex
            if let visible = all.first(where: { $0.isHittable }) {
                visible.tap()
            } else if let top = all.min(by: { $0.frame.minY < $1.frame.minY }) {
                top.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            }
            if canvas.waitForExistence(timeout: 15) { return }
        }
    }

    @MainActor
    private func note(_ app: XCUIApplication, _ name: String, _ text: String = "") {
        let s = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: s)
        a.name = name
        a.lifetime = .keepAlways
        add(a)
        if !text.isEmpty {
            let t = XCTAttachment(string: text)
            t.name = "log-\(name)"
            t.lifetime = .keepAlways
            add(t)
        }
        let dir = "/tmp/lw-kbd-shots"
        let dev = UIDevice.current.name.replacingOccurrences(of: " ", with: "-")
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? s.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(dev)-\(name).png"))
    }
}
#endif

