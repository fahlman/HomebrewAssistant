//
//  LocalizationTests.swift
//  Homebrew Assistant Tests
//
//  Purpose: Verifies that localization keys used by current routed views and
//  dashboard-driven homebrew options resolve to localized strings.
//  Covers: Built-in workflow titles, Choose Homebrew dashboard copy, bottom-bar
//  actions, and preparation status labels.
//  Does not cover: Full localization completeness, formatting, pluralization,
//  accessibility copy, or every user-facing string in the app.
//

import Foundation
import Testing

struct LocalizationTests {
    @Test func currentWorkflowAndDashboardLocalizationKeysExist() {
        let keys = [
            "workflow.internal.wilbrand.title",
            "workflow.internal.hackMii.title",
            "chooseHomebrew.availableHomebrew.sectionTitle",
            "chooseHomebrew.availableHomebrew.description",
            "chooseHomebrew.filter.label",
            "chooseHomebrew.sort.label",
            "chooseHomebrew.category.all",
            "chooseHomebrew.sort.category",
            "chooseHomebrew.sort.alphabetical",
            "chooseHomebrew.setupNamed.button",
            "chooseHomebrew.setupSelected.button",
            "chooseHomebrew.download.button",
            "chooseHomebrew.extraction.failed",
            "chooseHomebrew.download.failed",
            "chooseHomebrew.import.failed",
            "chooseHomebrew.chooseGeneratedArchive.button",
            "chooseHomebrew.chooseGeneratedArchive.panelMessage",
            "chooseHomebrew.review.button",
            "chooseHomebrew.review.title",
            "chooseHomebrew.review.available",
            "chooseHomebrew.review.capacity",
            "chooseHomebrew.review.files",
            "chooseHomebrew.review.size",
            "chooseHomebrew.review.spaceWarning",
            "sdSelection.simulated.button",
            "sdSelection.simulated.name",
            "sdSelection.simulated.help",
            "sdSelection.simulated.error",
            "export.error.unavailable",
            "export.error.unsupported",
            "export.error.invalid",
            "export.error.conflict",
            "export.error.space",
            "export.error.io",
            "export.error.verification",
            "export.error.cancelled",
            "export.checking",
            "export.copying",
            "export.verifying",
            "export.explanation",
            "export.reviewOnly",
            "export.cancel",
            "export.write",
            "export.success",
            "export.partial",
            "workflow.finished.title",
            "workflow.finished.restart",
            "workflow.finished.ejectHelp",
            "export.done",
            "chooseHomebrew.review.close",
            "chooseHomebrew.review.conflict",
            "chooseHomebrew.review.unavailable",
            "chooseHomebrew.review.reselect",
            "chooseHomebrew.status.notSelected",
            "chooseHomebrew.status.setupRequired",
            "chooseHomebrew.status.readyToDownload",
            "chooseHomebrew.status.downloading",
            "chooseHomebrew.status.extracting",
            "chooseHomebrew.status.generatedArchiveRequired",
            "chooseHomebrew.status.readyToSave",
            "chooseHomebrew.status.saving",
            "chooseHomebrew.status.saved",
            "chooseHomebrew.status.failed",
        ]

        for key in keys {
            #expect(localizedString(for: key) != key, "Missing localization for key: \(key)")
        }
    }

    private func localizedString(for key: String) -> String {
        Bundle.main.localizedString(forKey: key, value: key, table: nil)
    }
}
