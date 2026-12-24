// Exercise dashboard lifetime and card replacement independently of the UI.
import Foundation
import Testing
@testable import Homebrew_Assistant

@MainActor
struct WorkflowSessionControllerTests {
    @Test func browsingBeforeChoosingACardDoesNotEnableDownloads() throws {
        let session = makeSessionControllerWithDownloadableHackMii()
        let dashboard = session.homebrewDashboardController
        let option = try #require(dashboard.visibleOptions.first { $0.id == .builtIn(.hackMii) })
        dashboard.setOption(option, isSelected: true)
        #expect(session.volume == nil)
        #expect(session.actions.isEmpty)
        session.presentCardPicker()
        session.cancelCardPicker()
        #expect(session.cardPicker == nil)
        #expect(dashboard.isSelected(option))
        #expect(session.actions.isEmpty)
    }

    @Test func rejectedOrCancelledReplacementPreservesPreparedFiles() throws {
        let session = try readyReviewSession(MutableDiskMetadataProvider(metadata: reviewCard()))
        let active = session.sdSelectionController
        let review = try #require(session.fileReview)
        session.presentCardPicker()
        let picker = try #require(session.cardPicker)
        session.presentCardPicker()
        picker.handleVolumeSelection(.success([]))
        session.acceptCard(picker)
        #expect(session.cardPicker === picker)
        session.cancelCardPicker()
        #expect(session.sdSelectionController === active)
        #expect(session.volume == review.volume)
        #expect(session.fileReview?.id == review.id)
        #expect(session.actions.first?.titleKey == "export.write")
    }

    #if DEBUG
    @Test func acceptingNewCardReleasesOldCardAndIgnoresLateSelections() throws {
        let session = try readyReviewSession(MutableDiskMetadataProvider(metadata: reviewCard()))
        let old = session.sdSelectionController
        session.presentCardPicker()
        let stale = try #require(session.cardPicker)
        session.cancelCardPicker()
        session.presentCardPicker()
        let current = try #require(session.cardPicker)
        stale.selectSimulatedCard()
        session.acceptCard(stale)
        #expect(session.sdSelectionController === old)
        current.selectSimulatedCard()
        session.acceptCard(current)
        #expect(session.cardPicker == nil)
        #expect(session.sdSelectionController === current)
        #expect(old.selectedVolumeURL == nil)
        #expect(session.fileReview == nil)
        #expect(session.homebrewDashboardController.actionState == .nothingSelected)
        let directory = try #require(session.volume?.volumeURL)
        session.endSession()
        #expect(session.volume == nil)
        #expect(!FileManager.default.fileExists(atPath: directory.path))
    }
    #endif

    @Test func failedPreparationDoesNotOfferWrite() async {
        let volumeURL = URL(fileURLWithPath: "/Volumes/TestSD")
        let sessionController = makeSessionController(
            metadata: readySecureDigitalMetadata(for: volumeURL),
            homebrewDashboardController: HomebrewDashboardController(
                builtInHomebrewCatalog: BuiltInHomebrewCatalog(definitions: [
                    downloadableHackMiiDefinition()
                ]),
                preparationExecutor: ImmediateHomebrewPreparationExecutor(
                    payloadDownloader: ThrowingHomebrewPayloadDownloader(),
                    archiveExtractor: FakeHomebrewArchiveExtractor()
                )
            )
        )
        let hackMiiOption = sessionController.homebrewDashboardController.visibleOptions.first { option in
            option.source == .builtIn(.hackMii)
        }

        #expect(hackMiiOption != nil)
        guard let hackMiiOption else { return }

        sessionController.sdSelectionController.handleVolumeSelection(.success([volumeURL]))
        sessionController.homebrewDashboardController.setOption(hackMiiOption, isSelected: true)
        await sessionController.homebrewDashboardController.perform(.download)

        #expect(sessionController.homebrewDashboardController.actionState == .failed)
        #expect(sessionController.fileReview == nil)
    }

    @Test func busyPreparationHasNoActions() {
        let volumeURL = URL(fileURLWithPath: "/Volumes/TestSD")
        let sessionController = makeSessionController(
            metadata: readySecureDigitalMetadata(for: volumeURL),
            homebrewDashboardController: downloadingHackMiiController()
        )

        sessionController.sdSelectionController.handleVolumeSelection(.success([volumeURL]))

        #expect(sessionController.homebrewDashboardController.actionState == .downloading)
        #expect(sessionController.actions.isEmpty)
    }

    @Test func dashboardRefreshesCapacityWithoutReviewStep() throws {
        let provider = MutableDiskMetadataProvider(metadata: reviewCard())
        let session = try readyReviewSession(provider)
        let action = try #require(session.actions.first)
        #expect(action.titleKey == "export.write")

        provider.metadata = reviewCard(available: 6)
        session.sdSelectionController.revalidateSelectedVolume()
        let review = try #require(session.fileReview)
        #expect(review.volume.availableCapacityBytes == 6)
        #expect(review.totalBytes == 7)
        #expect(review.fileCount == 1)
        #expect(review.exceedsAvailableSpace)

        #expect(session.homebrewDashboardController.actionState == .readyToSave)
        provider.metadata = reviewCard(available: 7)
        session.sdSelectionController.revalidateSelectedVolume()
        #expect(session.fileReview?.exceedsAvailableSpace == false)
        #expect(session.fileReview?.id != review.id)
        let dashboard = session.homebrewDashboardController
        let option = try #require(dashboard.visibleOptions.first { $0.source == .builtIn(.hackMii) })
        dashboard.setOption(option, isSelected: false)
        #expect(session.fileReview == nil)
        action.perform()
        #expect(session.fileReview == nil)
        #expect(session.actions.isEmpty)
    }

    @Test func combinedReviewChecksForOverlappingPaths() async {
        let first = PreparedFileReview.Group(
            id: .publicRecipe("one"), name: "One",
            files: [PreparedFile(path: "Notes/task.txt", byteCount: 5, sha256: Data())]
        )
        for path in ["notes/task.txt", "Notes/task.txt", "Notes", "Notes/task.txt/page", "Notes/other"] {
            let second = PreparedFileReview.Group(
                id: .publicRecipe("two"), name: "Two",
                files: [PreparedFile(path: path, byteCount: 12, sha256: Data())]
            )
            let review = PreparedFileReview(volume: reviewCard(), groups: [first, second])
            let conflict = await review.firstConflictingPath()
            #expect(conflict == (path == "Notes/other" ? nil : path))
            #expect(review.fileCount == 2)
            #expect(review.totalBytes == 17)
        }
    }

    @Test func reviewRejectsMissingOrReplacedCard() throws {
        for replacement in [nil, reviewCard(id: "another"), reviewCard(id: nil)] {
            let provider = MutableDiskMetadataProvider(metadata: reviewCard())
            let session = try readyReviewSession(provider)
            let action = try #require(session.actions.first)
            provider.metadata = replacement
            session.sdSelectionController.revalidateSelectedVolume()
            action.perform()
            #expect(session.fileReview == nil)
            #expect(session.exportState == .idle)
            #expect(session.homebrewDashboardController.actionState == .nothingSelected)
            if replacement == nil {
                #expect(session.volume == nil)
            }
        }
    }

    @Test func changingVolumeClearsDashboardSummary() throws {
        let provider = MutableDiskMetadataProvider(metadata: reviewCard())
        let session = try readyReviewSession(provider)
        #expect(session.fileReview != nil)
        provider.metadata = reviewCard(id: "replacement")
        session.sdSelectionController.revalidateSelectedVolume()
        #expect(session.fileReview == nil)
        #expect(session.homebrewDashboardController.preparedGroups == nil)
    }

    private func reviewCard(id: String? = "card", available: Int64 = 100) -> DiskVolumeMetadata {
        DiskVolumeMetadata(
            volumeURL: URL(fileURLWithPath: "/Volumes/TestSD"), volumeUUID: id,
            protocolName: "Secure Digital", fileSystemType: "msdos",
            totalCapacityBytes: 100, availableCapacityBytes: available,
            isWritable: true, isRemovable: true, isInternal: false
        )
    }

    private func readyReviewSession(_ provider: MutableDiskMetadataProvider) throws -> WorkflowSessionController {
        let dashboard = readyToSaveHackMiiController()
        let session = makeSessionController(metadataProvider: provider, homebrewDashboardController: dashboard)
        let volume = try #require(provider.metadata)
        session.sdSelectionController.handleVolumeSelection(.success([volume.volumeURL]))
        let option = try #require(dashboard.visibleOptions.first { $0.source == .builtIn(.hackMii) })
        dashboard.setOption(option, isSelected: true)
        return session
    }

    private func makeSessionControllerWithDownloadableHackMii() -> WorkflowSessionController {
        makeSessionController(
            metadataProvider: MutableDiskMetadataProvider(metadata: nil),
            homebrewDashboardController: downloadableHackMiiController()
        )
    }

    private func makeSessionController(
        metadata: DiskVolumeMetadata?,
        homebrewDashboardController: HomebrewDashboardController? = nil
    ) -> WorkflowSessionController {
        makeSessionController(
            metadataProvider: MutableDiskMetadataProvider(metadata: metadata),
            homebrewDashboardController: homebrewDashboardController
        )
    }

    private func makeSessionController(
        metadataProvider: MutableDiskMetadataProvider,
        homebrewDashboardController: HomebrewDashboardController? = nil
    ) -> WorkflowSessionController {
        let scopedAccessManager = ScopedAccessManager(accessSessionFactory: FakeSecurityScopedAccessSessionFactory())
        let sdCardValidationService = SDCardValidationService(metadataProvider: metadataProvider)
        let sdSelectionController = SDSelectionController(
            scopedAccessManager: scopedAccessManager,
            sdCardValidationService: sdCardValidationService,
            diskUtilityOpener: FakeDiskUtilityOpener()
        )

        return WorkflowSessionController(
            sdSelectionController: sdSelectionController,
            homebrewDashboardController: homebrewDashboardController
        )
    }

    private func downloadableHackMiiController() -> HomebrewDashboardController {
        HomebrewDashboardController(
            builtInHomebrewCatalog: BuiltInHomebrewCatalog(definitions: [
                downloadableHackMiiDefinition()
            ]),
            preparationExecutor: ImmediateHomebrewPreparationExecutor(
                payloadDownloader: FakeHomebrewPayloadDownloader(),
                archiveExtractor: FakeHomebrewArchiveExtractor()
            )
        )
    }

    private func downloadingHackMiiController() -> HomebrewDashboardController {
        HomebrewDashboardController(
            builtInHomebrewCatalog: BuiltInHomebrewCatalog(definitions: [
                downloadableHackMiiDefinition()
            ]),
            preparationStateStore: preparationStateStore(
                optionID: HomebrewOptionID.builtIn(.hackMii),
                status: .downloading(progress: 0.5)
            ),
            selectedOptionIDs: [HomebrewOptionID.builtIn(.hackMii)]
        )
    }

    private func readyToSaveHackMiiController() -> HomebrewDashboardController {
        HomebrewDashboardController(
            builtInHomebrewCatalog: BuiltInHomebrewCatalog(),
            preparationStateStore: preparationStateStore(
                optionID: HomebrewOptionID.builtIn(.hackMii),
                status: .readyToSave
            )
        )
    }

    private func preparationStateStore(
        optionID: HomebrewOption.ID,
        status: HomebrewPreparationStatus
    ) -> HomebrewPreparationStateStore {
        var preparationStateStore = HomebrewPreparationStateStore()
        preparationStateStore.seed(status, for: optionID)
        return preparationStateStore
    }

    private func downloadableHackMiiDefinition() -> HomebrewDefinition {
        HomebrewDefinition(
            id: HomebrewOptionID.builtIn(.hackMii),
            name: "HackMii",
            summaryKey: "chooseHomebrew.hackMii.description",
            category: .installers,
            systemImageName: "hammer",
            sortOrder: 101,
            preparationKind: .downloadable,
            downloadRequest: HomebrewDownloadRequest(
                approvedBaseURL: URL(string: "https://example.com/")!,
                payloadFileName: "hackmii.zip",
                expectedSHA256: "fake-test-downloader-does-not-read-this"
            ),
            source: .builtIn(.hackMii)
        )
    }
}
