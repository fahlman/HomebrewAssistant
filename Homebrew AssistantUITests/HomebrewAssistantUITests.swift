//
//  HomebrewAssistantUITests.swift
//  Homebrew Assistant UI Tests
//
//  Purpose: Provides a minimal UI smoke test for the app launch path.
//

import AppKit
import XCTest

@MainActor
final class HomebrewAssistantUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testDashboardAndTemporaryCardSelection() async throws {
        // Exercise a normal macOS launch of the product beside this runner.
        // Terminate only our own instance, leaving any other window untouched.
        let url = Bundle.main.bundleURL.deletingLastPathComponent().appending(path: "Homebrew Assistant.app")
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        let instance = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        let app = XCUIApplication(url: url)
        defer {
            if let identifier = instance.bundleIdentifier,
               NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
                .map(\.processIdentifier) == [instance.processIdentifier] {
                app.terminate()
            } else {
                instance.terminate()
            }
        }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5), "Homebrew Assistant stayed in the background")

        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        XCTAssertTrue(sheet.buttons["bottom.contextual.sdSelection.chooseSDCard.button"].exists)
        sheet.buttons["sdSelection.cancel"].click()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
        let choose = app.buttons["dashboard.chooseCard"]
        XCTAssertTrue(choose.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["bottom.next"].exists)
        #if DEBUG
        choose.click()
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        sheet.buttons["sdSelection.simulate"].click()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
        let card = app.staticTexts["dashboard.cardName"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        let toggle = app.descendants(matching: .any)["homebrew.option.toggle.builtIn:hackMii"]
        let download = app.buttons["bottom.contextual.chooseHomebrew.download.button"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "Checkboxes: \(app.checkBoxes.debugDescription)")
        XCTAssertFalse(download.exists)
        toggle.click()
        XCTAssertTrue(download.waitForExistence(timeout: 5))
        XCTAssertTrue(download.isEnabled)
        choose.click()
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        sheet.buttons["sdSelection.cancel"].click()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
        XCTAssertTrue(card.exists)
        XCTAssertTrue(download.isEnabled)
        XCTAssertEqual(app.windows.containing(.button, identifier: "dashboard.chooseCard").count, 1)
        XCTAssertFalse(app.buttons["bottom.next"].exists)
        XCTAssertFalse(app.buttons["bottom.contextual.chooseHomebrew.review.button"].exists)
        XCTAssertFalse(app.sheets.firstMatch.exists)
        toggle.click()
        XCTAssertTrue(download.waitForNonExistence(timeout: 5))
        #endif
    }
}
