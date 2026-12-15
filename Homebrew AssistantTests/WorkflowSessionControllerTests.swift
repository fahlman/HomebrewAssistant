//
//  WorkflowSessionControllerTests.swift
//  Homebrew Assistant Tests
//
//  Purpose: Verifies active workflow session controller wiring.
//  Covers: Session controller construction, selected-step bottom-bar state
//  snapshots, synchronization from SD card readiness into fixed workflow-step
//  completion state, and synchronization from Choose Homebrew dashboard
//  completion into fixed workflow-step completion state.
//  Does not cover: SwiftUI layout, sidebar rendering, native button rendering,
//  native scoped access, native disk metadata lookup, downloads, staging, or
//  file writes.
//

import Foundation
import Testing
@testable import Homebrew_Assistant

@MainActor
struct WorkflowSessionControllerTests {
    @Test func sessionCreatesSharedControllers() {
        let sessionController = WorkflowSessionController()

        #expect(sessionController.coordinator.workflowItems == [
            .fixed(.sdCardSelection),
            .fixed(.chooseItems)
        ])
        #expect(sessionController.sdSelectionController.readiness == nil)
        #expect(sessionController.homebrewDashboardController.visibleOptions.map(\.source) == [
            .builtIn(.wilbrand),
            .builtIn(.hackMii)
        ])
    }

    @Test func readySDCardSelectionCompletesFixedSDCardStep() {
        let volumeURL = URL(fileURLWithPath: "/Volumes/TestSD")
        let sessionController = makeSessionController(metadata: readySecureDigitalMetadata(for: volumeURL))

        sessionController.sdSelectionController.handleVolumeSelection(.success([volumeURL]))

        #expect(sessionController.coordinator.isCompleted(.fixed(.sdCardSelection)))
        #expect(sessionController.coordinator.canSelect(.fixed(.chooseItems)))
    }

    @Test func readySDCardSelectionMakesNextTheDefaultBottomBarAction() {
        let volumeURL = URL(fileURLWithPath: "/Volumes/TestSD")
        let sessionController = makeSessionController(metadata: readySecureDigitalMetadata(for: volumeURL))

        sessionController.sdSelectionController.handleVolumeSelection(.success([volumeURL]))

        #expect(sessionController.bottomBarState.canGoForward)
        #expect(sessionController.bottomBarState.configuration.defaultAction == .next)
    }

    @Test func unavailableSDCardSelectionDoesNotCompleteFixedSDCardStep() {
        let volumeURL = URL(fileURLWithPath: "/Volumes/TestSD")
        let sessionController = makeSessionController(metadata: unsupportedFilesystemSecureDigitalMetadata(for: volumeURL))

        sessionController.sdSelectionController.handleVolumeSelection(.success([volumeURL]))

        #expect(!sessionController.coordinator.isCompleted(.fixed(.sdCardSelection)))
        #expect(!sessionController.coordinator.canSelect(.fixed(.chooseItems)))
        #expect(sessionController.coordinator.state(for: .fixed(.sdCardSelection)).status == .failed)
    }

    @Test func unavailableSDCardSelectionOffersDiskUtilityBeforeChooseSDCard() {
        let volumeURL = URL(fileURLWithPath: "/Volumes/TestSD")
        let sessionController = makeSessionController(metadata: unsupportedFilesystemSecureDigitalMetadata(for: volumeURL))

        sessionController.sdSelectionController.handleVolumeSelection(.success([volumeURL]))

        #expect(!sessionController.bottomBarState.canGoForward)
        #expect(sessionController.bottomBarState.configuration.contextualActions.map(\.titleKey) == [
            "sdSelection.openDiskUtility.button",
            "sdSelection.chooseSDCard.button"
        ])
        #expect(sessionController.bottomBarState.configuration.contextualActions.map(\.systemImageName) == [
            "externaldrive.badge.gearshape",
            "sdcard"
        ])
        #expect(sessionController.bottomBarState.configuration.defaultAction == nil)
    }

    @Test func openingDiskUtilityLeavesNoDefaultAction() {
        let volumeURL = URL(fileURLWithPath: "/Volumes/TestSD")
        let sessionController = makeSessionController(metadata: unsupportedFilesystemSecureDigitalMetadata(for: volumeURL))

        sessionController.sdSelectionController.handleVolumeSelection(.success([volumeURL]))
        sessionController.bottomBarState.configuration.contextualActions.first?.perform()

        #expect(sessionController.sdSelectionController.actionState == .unsupportedFilesystem)
        #expect(sessionController.bottomBarState.configuration.defaultAction == nil)
    }

    @Test func changingFromReadyToUnavailableInvalidatesFixedSDCardStep() {
        let volumeURL = URL(fileURLWithPath: "/Volumes/TestSD")
        let metadataProvider = MutableDiskMetadataProvider(metadata: readySecureDigitalMetadata(for: volumeURL))
        let sessionController = makeSessionController(metadataProvider: metadataProvider)

        sessionController.sdSelectionController.handleVolumeSelection(.success([volumeURL]))
        #expect(sessionController.coordinator.isCompleted(.fixed(.sdCardSelection)))

        metadataProvider.metadata = unsupportedFilesystemSecureDigitalMetadata(for: volumeURL)
        sessionController.sdSelectionController.handleVolumeSelection(.success([volumeURL]))

        #expect(!sessionController.coordinator.isCompleted(.fixed(.sdCardSelection)))
        #expect(sessionController.coordinator.selectedItemID == WorkflowItem.fixed(.sdCardSelection).id)
    }

    @Test func returningToDiskAccessRevalidatesSelectedSDCard() {
        let volumeURL = URL(fileURLWithPath: "/Volumes/TestSD")
        let metadataProvider = MutableDiskMetadataProvider(metadata: readySecureDigitalMetadata(for: volumeURL))
        let sessionController = makeSessionController(metadataProvider: metadataProvider)

        sessionController.sdSelectionController.handleVolumeSelection(.success([volumeURL]))
        sessionController.goForward()
        #expect(sessionController.coordinator.selectedItem == .fixed(.chooseItems))

        metadataProvider.metadata = unsupportedFilesystemSecureDigitalMetadata(for: volumeURL)
        sessionController.goBack()

        #expect(sessionController.coordinator.selectedItem == .fixed(.sdCardSelection))
        #expect(sessionController.sdSelectionController.readiness == .unavailable(
            reason: .unsupportedFileSystem,
            metadata: unsupportedFilesystemSecureDigitalMetadata(for: volumeURL)
        ))
        #expect(!sessionController.coordinator.isCompleted(.fixed(.sdCardSelection)))
        #expect(!sessionController.coordinator.canSelect(.fixed(.chooseItems)))
        #expect(!sessionController.bottomBarState.canGoForward)
    }

    @Test func replacingCardAtSameMountResetsPreparationButRevisitingDoesNot() throws {
        let url = URL(fileURLWithPath: "/Volumes/TestSD")
        func metadata(_ uuid: String) -> DiskVolumeMetadata {
            DiskVolumeMetadata(volumeURL: url, volumeUUID: uuid, protocolName: "Secure Digital",
                               fileSystemType: "msdos", isWritable: true, isRemovable: true, isInternal: true)
        }
        let provider = MutableDiskMetadataProvider(metadata: metadata("first"))
        let session = makeSessionController(metadataProvider: provider)
        session.sdSelectionController.handleVolumeSelection(.success([url]))
        session.goForward()
        let dashboard = session.homebrewDashboardController
        let option = try #require(dashboard.visibleOptions.first)
        dashboard.setOption(option, isSelected: true)
        session.goBack()
        #expect(dashboard.isSelected(option))
        provider.metadata = metadata("replacement")
        session.sdSelectionController.revalidateSelectedVolume()
        #expect(!dashboard.isSelected(option))
        #expect(session.coordinator.canGoForward)
    }

    @Test func movingToChooseHomebrewRefreshesBottomBarState() {
        let volumeURL = URL(fileURLWithPath: "/Volumes/TestSD")
        let sessionController = makeSessionController(metadata: readySecureDigitalMetadata(for: volumeURL))

        sessionController.sdSelectionController.handleVolumeSelection(.success([volumeURL]))
        sessionController.goForward()

        #expect(sessionController.coordinator.selectedItem == .fixed(.chooseItems))
        #expect(sessionController.bottomBarState.canGoBack)
        #expect(!sessionController.bottomBarState.canGoForward)
        #expect(sessionController.bottomBarState.configuration.contextualActions.isEmpty)
        #expect(sessionController.bottomBarState.configuration.defaultAction == nil)
    }

    @Test func selectingHomebrewDoesNotCompleteChooseHomebrewStep() {
        let sessionController = WorkflowSessionController()
        let hackMiiOption = sessionController.homebrewDashboardController.visibleOptions.first { option in
            option.source == .builtIn(.hackMii)
        }

        #expect(hackMiiOption != nil)
        guard let hackMiiOption else { return }

        sessionController.homebrewDashboardController.setOption(hackMiiOption, isSelected: true)

        #expect(!sessionController.coordinator.isCompleted(.fixed(.chooseItems)))
        #expect(sessionController.coordinator.state(for: .fixed(.chooseItems)).status == .inProgress)
    }

    @Test func selectingSetupRequiredHomebrewOffersSetupWithoutMakingItDefault() {
        let volumeURL = URL(fileURLWithPath: "/Volumes/TestSD")
        let sessionController = makeSessionController(metadata: readySecureDigitalMetadata(for: volumeURL))
        let wilbrandOption = sessionController.homebrewDashboardController.visibleOptions.first { option in
            option.source == .builtIn(.wilbrand)
        }

        #expect(wilbrandOption != nil)
        guard let wilbrandOption else { return }

        sessionController.sdSelectionController.handleVolumeSelection(.success([volumeURL]))
        sessionController.goForward()
        sessionController.homebrewDashboardController.setOption(wilbrandOption, isSelected: true)

        #expect(sessionController.bottomBarState.canGoBack)
        #expect(!sessionController.bottomBarState.canGoForward)
        #expect(sessionController.bottomBarState.configuration.contextualActions.map(\.titleKey) == [
            HomebrewPreparationAction.setUp(optionName: "Wilbrand").titleKey
        ])
        #expect(sessionController.bottomBarState.configuration.contextualActions.map(\.titleArguments) == [
            HomebrewPreparationAction.setUp(optionName: "Wilbrand").titleArguments
        ])
        #expect(sessionController.bottomBarState.configuration.defaultAction == nil)
    }

    @Test func failedHomebrewPreparationMarksChooseHomebrewStepFailed() async {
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
        sessionController.goForward()
        sessionController.homebrewDashboardController.setOption(hackMiiOption, isSelected: true)
        await sessionController.homebrewDashboardController.perform(.download)

        #expect(sessionController.homebrewDashboardController.actionState == .failed)
        #expect(sessionController.coordinator.state(for: .fixed(.chooseItems)).status == .failed)
    }

    @Test func busyHomebrewPreparationDisablesForwardAndContextualActions() {
        let volumeURL = URL(fileURLWithPath: "/Volumes/TestSD")
        let sessionController = makeSessionController(
            metadata: readySecureDigitalMetadata(for: volumeURL),
            homebrewDashboardController: downloadingHackMiiController()
        )

        sessionController.sdSelectionController.handleVolumeSelection(.success([volumeURL]))
        sessionController.goForward()

        #expect(sessionController.homebrewDashboardController.actionState == .downloading)
        #expect(!sessionController.bottomBarState.canGoForward)
        #expect(sessionController.bottomBarState.configuration.canGoForwardOverride == false)
        #expect(sessionController.bottomBarState.configuration.contextualActions.isEmpty)
    }

    #if DEBUG
    @Test func simulatedCardIsWindowLocalAndExpiresWhenReset() throws {
        let first = WorkflowSessionController()
        let other = WorkflowSessionController()
        let card = first.sdSelectionController
        card.selectSimulatedCard()
        let url = try #require(card.selectedVolumeURL)
        #expect(!card.scopedAccessManager.isAccessingSelectedVolume)
        #expect(first.bottomBarState.canGoForward)
        #expect(!other.bottomBarState.canGoForward)
        first.goForward()
        #expect(first.coordinator.selectedItem == .fixed(.chooseItems))
        first.goBack()
        #expect(card.selectedVolumeURL == url)
        card.reset()
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(!first.bottomBarState.canGoForward)
    }
    #endif

    @Test func dashboardRefreshesCapacityWithoutReviewStep() throws {
        let provider = MutableDiskMetadataProvider(metadata: reviewCard())
        let session = try readyReviewSession(provider)
        let action = try #require(session.bottomBarState.configuration.contextualActions.first)
        #expect(action.titleKey == "export.write")
        #expect(!session.bottomBarState.showsNext)
        #expect(session.bottomBarState.configuration.defaultAction == nil)

        provider.metadata = reviewCard(available: 6)
        session.sdSelectionController.revalidateSelectedVolume()
        let review = try #require(session.fileReview)
        #expect(review.volume.availableCapacityBytes == 6)
        #expect(review.totalBytes == 7)
        #expect(review.fileCount == 1)
        #expect(review.exceedsAvailableSpace)
        #expect(!session.coordinator.isCompleted(.fixed(.chooseItems)))
        #expect(!session.bottomBarState.canGoForward)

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
        #expect(session.bottomBarState.configuration.contextualActions.isEmpty)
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
            let action = try #require(session.bottomBarState.configuration.contextualActions.first)
            provider.metadata = replacement
            session.sdSelectionController.revalidateSelectedVolume()
            action.perform()
            #expect(session.fileReview == nil)
            #expect(session.exportState == .idle)
            #expect(session.homebrewDashboardController.actionState == .nothingSelected)
            #expect(!session.coordinator.isCompleted(.fixed(.chooseItems)))
            if replacement == nil {
                #expect(session.coordinator.selectedItem == .fixed(.sdCardSelection))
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
        session.goForward()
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
            coordinator: WorkflowCoordinator(),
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
