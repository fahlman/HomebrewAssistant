//
//  HomebrewAssistantUITests.swift
//  Homebrew Assistant UI Tests
//
//  Purpose: Provides a minimal UI smoke test for the app launch path.
//

import XCTest

@MainActor
final class HomebrewAssistantUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testAppLaunchesToDiskAccess() {
        let app = XCUIApplication()
        app.launch()
        if app.state != .runningForeground { app.activate() }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5), "Homebrew Assistant stayed in the background")

        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 5), "No workflow window opened")
        XCTAssertTrue(window.buttons["bottom.quit"].exists)
        XCTAssertTrue(window.buttons["bottom.contextual.sdSelection.chooseSDCard.button"].exists)
        let next = window.buttons["bottom.next"]
        XCTAssertTrue(next.exists)
        XCTAssertFalse(next.isEnabled)
    }
}
