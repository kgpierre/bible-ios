import XCTest

/// The save toast appears only after the chapter save commits, then dismisses itself.
final class SaveConfirmationUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    private func run(dark: Bool) throws {
        let app = XCUIApplication()
        app.launchEnvironment["BIBLE_TEST_STORE"] = UUID().uuidString
        app.launchEnvironment["BIBLE_TEST_CHAPTER"] = "JHN:3"
        app.launch()
        if dark {
            app.buttons["appearanceButton"].tap()
            XCTAssertTrue(app.navigationBars["Appearance"].waitForExistence(timeout: 5))
            app.buttons["Dark"].tap()
            app.buttons["appearanceDoneButton"].tap()
        }
        let save = app.buttons["saveChapterButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        save.tap()
        let toast = app.otherElements["saveConfirmationToast"]
        XCTAssertTrue(toast.waitForExistence(timeout: 3))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = dark ? "toast-dark" : "toast-light"; shot.lifetime = .keepAlways
        add(shot)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/private/tmp/bible-save-build/toast-\(dark ? "dark" : "light").png"))
        _ = app.buttons["saveConfirmationUndo"].exists
        // Dismisses itself.
        let gone = NSPredicate(format: "exists == false")
        wait(for: [XCTNSPredicateExpectation(predicate: gone, object: toast)], timeout: 6)
    }

    @MainActor func testToastLight() throws { try run(dark: false) }
    @MainActor func testToastDark() throws { try run(dark: true) }
}
