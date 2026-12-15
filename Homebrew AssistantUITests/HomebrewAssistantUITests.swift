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

    func testAppLaunchesToDiskAccess() async throws {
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

        let window = app.windows.containing(.button, identifier: "bottom.quit").firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 5), "No workflow window among \(app.windows.count) accessible windows")
        XCTAssertTrue(window.buttons["bottom.quit"].exists)
        XCTAssertTrue(window.buttons["bottom.contextual.sdSelection.chooseSDCard.button"].exists)
        let next = window.buttons["bottom.next"]
        XCTAssertTrue(next.exists)
        XCTAssertFalse(next.isEnabled)
        #if DEBUG
        let simulate = window.buttons["sdSelection.simulate"]
        XCTAssertTrue(simulate.exists)
        simulate.click()
        XCTAssertTrue(next.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        next.click()
        // The first window query requires Quit, which becomes Back after navigation.
        XCTAssertTrue(app.buttons["bottom.back"].waitForExistence(timeout: 5))
        let toggle = app.descendants(matching: .any)["homebrew.option.toggle.builtIn:hackMii"]
        let download = app.buttons["bottom.contextual.chooseHomebrew.download.button"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "Checkboxes: \(app.checkBoxes.debugDescription)")
        XCTAssertFalse(download.exists)
        toggle.click()
        XCTAssertTrue(download.waitForExistence(timeout: 5))
        XCTAssertTrue(download.isEnabled)
        XCTAssertFalse(app.buttons["bottom.next"].exists)
        XCTAssertFalse(app.buttons["bottom.contextual.chooseHomebrew.review.button"].exists)
        XCTAssertFalse(app.sheets.firstMatch.exists)
        toggle.click()
        XCTAssertTrue(download.waitForNonExistence(timeout: 5))
        #endif
    }
}
