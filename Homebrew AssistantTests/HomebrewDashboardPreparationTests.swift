//
//  HomebrewDashboardPreparationTests.swift
//  Homebrew Assistant Tests
//
//  Purpose: Verifies Choose Homebrew preparation execution behavior.
//

import Foundation
import Testing
@testable import Homebrew_Assistant

@MainActor
extension HomebrewDashboardControllerTests {
    @Test func performChooseGeneratedArchiveImportsStagesAndExtractsWilbrandZip() async throws {
        let archiveURL = try makeWilbrandArchive()
        defer { try? FileManager.default.removeItem(at: archiveURL.deletingLastPathComponent()) }
        let archiveSelector = FakeGeneratedArchiveSelector(selectedArchiveURL: archiveURL)
        let controller = wilbrandController(generatedArchiveSelector: archiveSelector)
        let wilbrandOption = try requireWilbrandOption(in: controller)

        select(wilbrandOption, in: controller)
        await controller.perform(.setUp(optionName: "Wilbrand"))
        await controller.perform(.chooseGeneratedArchive)

        #expect(controller.status(for: wilbrandOption) == .readyToSave)
        #expect(controller.actionState == .readyToSave)
        #expect(controller.preparedPayloadURL(for: wilbrandOption)?.lastPathComponent == "input.zip")
        #expect(controller.extractedPayloadDirectoryURL(for: wilbrandOption)?.lastPathComponent == "files")
    }

    @Test func performSetUpOpensWilbrandBrowserAndWaitsForGeneratedArchive() async throws {
        let browserOpener = FakeBrowserOpener()
        let controller = wilbrandController(browserOpener: browserOpener)
        let wilbrandOption = try requireWilbrandOption(in: controller)

        select(wilbrandOption, in: controller)
        await controller.perform(.setUp(optionName: "Wilbrand"))

        #expect(browserOpener.openedURLs.map(\.absoluteString) == ["https://wilbrand.donut.eu.org"])
        #expect(controller.status(for: wilbrandOption) == .generatedArchiveRequired)
        #expect(controller.actionState == .needsGeneratedArchiveFile)
    }

    @Test func performDownloadMovesReadyToDownloadOptionsToReadyToSave() async throws {
        let controller = downloadableHackMiiController()
        let hackMiiOption = try requireHackMiiOption(in: controller)

        select(hackMiiOption, in: controller)
        await controller.perform(.download)

        #expect(controller.status(for: hackMiiOption) == .readyToSave)
        #expect(controller.actionState == .readyToSave)
        #expect(controller.preparedPayloadURL(for: hackMiiOption)?.lastPathComponent == "input.zip")
        #expect(controller.extractedPayloadDirectoryURL(for: hackMiiOption)?.lastPathComponent == "files")
    }

    @Test func performDownloadRecordsSuccessfulDownloadDiagnostics() async throws {
        let diagnosticsStore = HomebrewPreparationDiagnosticsStore()
        let controller = downloadableHackMiiController(diagnosticsStore: diagnosticsStore)
        let hackMiiOption = try requireHackMiiOption(in: controller)

        select(hackMiiOption, in: controller)
        await controller.perform(.download)

        #expect(controller.preparationDiagnostics.map(\.action) == [
            .downloadRequested,
            .extractionStarted,
            .extractionCompleted,
            .downloadCompleted
        ])
        #expect(controller.preparationDiagnostics.map(\.optionID) == [
            hackMiiOption.id,
            hackMiiOption.id,
            hackMiiOption.id,
            hackMiiOption.id
        ])
    }

    @Test func performDownloadRecordsFailedDownloadDiagnostics() async throws {
        let diagnosticsStore = HomebrewPreparationDiagnosticsStore()
        let controller = downloadableHackMiiController(
            payloadDownloader: ThrowingHomebrewPayloadDownloader(),
            diagnosticsStore: diagnosticsStore
        )
        let hackMiiOption = try requireHackMiiOption(in: controller)

        select(hackMiiOption, in: controller)
        await controller.perform(.download)

        #expect(controller.status(for: hackMiiOption) == .failed(message: String(localized: "chooseHomebrew.download.failed")))
        #expect(controller.preparationDiagnostics.map(\.action) == [
            .downloadRequested,
            .downloadFailed
        ])
    }

    @Test func checksumVerifierAcceptsMatchingSHA256() throws {
        let payloadURL = try makeTemporaryPayload(contents: Data("abc".utf8))
        defer { try? FileManager.default.removeItem(at: payloadURL.deletingLastPathComponent()) }
        let verifier = SHA256HomebrewPayloadChecksumVerifier()

        try verifier.verifyDownloadedPayload(
            at: payloadURL,
            expectedSHA256: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
    }

    @Test func checksumVerifierRejectsMismatchedSHA256() throws {
        let payloadURL = try makeTemporaryPayload(contents: Data("abc".utf8))
        defer { try? FileManager.default.removeItem(at: payloadURL.deletingLastPathComponent()) }
        let verifier = SHA256HomebrewPayloadChecksumVerifier()

        #expect(throws: HomebrewPayloadChecksumError.checksumMismatch(
            expectedSHA256: "0000000000000000000000000000000000000000000000000000000000000000",
            actualSHA256: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )) {
            try verifier.verifyDownloadedPayload(
                at: payloadURL,
                expectedSHA256: "0000000000000000000000000000000000000000000000000000000000000000"
            )
        }
    }

    @Test func checksumVerifierRequiresExpectedSHA256() throws {
        let payloadURL = try makeTemporaryPayload(contents: Data("abc".utf8))
        defer { try? FileManager.default.removeItem(at: payloadURL.deletingLastPathComponent()) }
        let verifier = SHA256HomebrewPayloadChecksumVerifier()

        #expect(throws: HomebrewPayloadChecksumError.missingExpectedSHA256) {
            try verifier.verifyDownloadedPayload(
                at: payloadURL,
                expectedSHA256: nil
            )
        }
    }

    @Test func performDownloadUpdatesHiddenSelectedOptions() async throws {
        let controller = downloadableHackMiiController()
        let hackMiiOption = try requireHackMiiOption(in: controller)

        select(hackMiiOption, in: controller)
        controller.selectedCategoryFilter = .category(.exploits)
        await controller.perform(.download)

        let visibleSources = controller.visibleOptions.map(\.source)
        let expectedSources: [HomebrewOption.Source] = []

        #expect(visibleSources == expectedSources)
        #expect(controller.status(for: hackMiiOption) == .readyToSave)
        #expect(controller.actionState == .readyToSave)
    }

    @Test func performSaveFailsUntilSDCardWriteIsImplemented() async throws {
        let controller = readyToSaveHackMiiController()
        let hackMiiOption = try requireHackMiiOption(in: controller)

        select(hackMiiOption, in: controller)
        await controller.perform(.save)

        #expect(controller.status(for: hackMiiOption) == .failed(message: String(localized: "chooseHomebrew.save.notImplemented")))
        #expect(controller.preparationTransitions.last?.reason == .saveFailed)
        #expect(controller.actionState == .failed)
    }

    @Test func preparationActionsRecordObservableStartProgressAndCompletionTransitions() async throws {
        let controller = downloadableHackMiiController()
        let hackMiiOption = try requireHackMiiOption(in: controller)

        select(hackMiiOption, in: controller)
        await controller.perform(.download)

        let recordedDownloadStart = controller.preparationTransitions.contains {
            $0.optionID == hackMiiOption.id
                && $0.reason == .downloadStarted
                && $0.newStatus == .downloading(progress: 0)
        }
        let recordedDownloadProgress = controller.preparationTransitions.contains {
            $0.optionID == hackMiiOption.id
                && $0.reason == .downloadProgressed
                && $0.newStatus == .downloading(progress: 0.5)
        }
        let recordedDownloadCompletion = controller.preparationTransitions.contains {
            $0.optionID == hackMiiOption.id
                && $0.reason == .downloadCompleted
                && $0.newStatus == .readyToSave
        }

        #expect(recordedDownloadStart)
        #expect(recordedDownloadProgress)
        #expect(recordedDownloadCompletion)
    }

    @Test func hiddenFailureBlocksSavingTheReadySubset() async throws {
        var store = HomebrewPreparationStateStore()
        store.seed(.readyToSave, for: .builtIn(.hackMii))
        store.seed(.failed(message: "Failed to prepare"), for: .builtIn(.wilbrand))
        let controller = HomebrewDashboardController(preparationStateStore: store)
        let ready = try requireHackMiiOption(in: controller)
        let failed = try requireWilbrandOption(in: controller)
        select(ready, in: controller)
        select(failed, in: controller)
        controller.selectedCategoryFilter = .category(.installers)

        #expect(controller.actionState == .failed)
        #expect(controller.hiddenFailureMessages == ["Failed to prepare"])
        let transitions = controller.preparationTransitions
        await controller.perform(.save)
        #expect(controller.preparationTransitions == transitions)
        #expect(controller.status(for: ready) == .readyToSave)

        deselect(failed, in: controller)
        #expect(controller.actionState == .readyToSave)
        #expect(controller.hiddenFailureMessages.isEmpty)
    }

    @Test func performSaveUpdatesHiddenSelectedOptions() async throws {
        let controller = readyToSaveHackMiiController()
        let hackMiiOption = try requireHackMiiOption(in: controller)

        select(hackMiiOption, in: controller)
        controller.selectedCategoryFilter = .category(.exploits)
        await controller.perform(.save)

        let visibleSources = controller.visibleOptions.map(\.source)
        let expectedSources: [HomebrewOption.Source] = []
        let hackMiiStatus = controller.status(for: hackMiiOption)
        let actionState = controller.actionState

        #expect(visibleSources == expectedSources)
        #expect(hackMiiStatus == .failed(message: String(localized: "chooseHomebrew.save.notImplemented")))
        #expect(actionState == .failed)
        // The hidden card can't explain the failure, so the dashboard does.
        #expect(controller.hiddenFailureMessages == [String(localized: "chooseHomebrew.save.notImplemented")])
        #expect(controller.selectedCategoryFilter == .category(.exploits))

        controller.selectedCategoryFilter = .all
        #expect(controller.hiddenFailureMessages.isEmpty)

        controller.selectedCategoryFilter = .category(.exploits)
        deselect(hackMiiOption, in: controller)
        #expect(controller.hiddenFailureMessages.isEmpty)
    }

    @Test func hiddenSaveFailuresAreExplainedOnce() async throws {
        var preparationStateStore = HomebrewPreparationStateStore()
        preparationStateStore.seed(.readyToSave, for: .publicRecipe("setup-one"))
        preparationStateStore.seed(.readyToSave, for: .publicRecipe("setup-two"))
        let controller = HomebrewDashboardController(
            builtInHomebrewCatalog: catalogWithTwoSetupRequiredPublicRecipes(),
            preparationStateStore: preparationStateStore
        )
        let options = controller.visibleOptions
        for option in options {
            select(option, in: controller)
        }

        controller.selectedCategoryFilter = .category(.installers)
        await controller.perform(.save)

        #expect(controller.hiddenFailureMessages == [String(localized: "chooseHomebrew.save.notImplemented")])

        // One visible card now shows the message, so it isn't repeated above.
        controller.selectedCategoryFilter = .category(.exploits)
        #expect(controller.hiddenFailureMessages.isEmpty)
    }
}
