// Exercise the production file service with inert data and isolated directories.
import Combine
import CryptoKit
import Foundation
import Testing
@testable import Homebrew_Assistant

@MainActor
struct SDExportTests {
    private struct Fixture {
        let temporary: PreparationAttempt
        let prepared: PreparedHomebrew
        let review: PreparedFileReview
        let bytes = Data(repeating: 41, count: 140_000)
        var root: URL { temporary.directory }
        var output: URL { root.appending(path: "Notes/one.txt") }

        init() throws {
            let destination = try PreparationAttempt()
            let source = try PreparationAttempt()
            let bytes = self.bytes
            let files = ["Notes/one.txt", "Notes/two.txt"].map {
                PreparedFile(path: $0, byteCount: Int64(bytes.count), sha256: Data(SHA256.hash(data: bytes)))
            }
            try FileManager.default.createDirectory(at: source.output.appending(path: "Notes"), withIntermediateDirectories: true)
            for file in files { try bytes.write(to: source.output.appending(path: file.path)) }
            temporary = destination
            prepared = PreparedHomebrew(attempt: source, files: files)
            review = PreparedFileReview(volume: Self.volume(destination.directory), groups: [
                .init(id: .builtIn(.hackMii), name: "Sample", files: files)
            ])
        }

        static func volume(_ root: URL, uuid: String = "A", free: Int64 = 1_000_000,
                           format: String = "fat32", internalDisk: Bool? = false) -> DiskVolumeMetadata {
            DiskVolumeMetadata(volumeURL: root, volumeUUID: uuid, protocolName: "Secure Digital",
                               fileSystemType: format, availableCapacityBytes: free,
                               isWritable: true, isRemovable: true, isInternal: internalDisk)
        }

        func run(_ report: SDExportService.Report = { _ in }) async throws {
            let volume = review.volume
            try await SDExportService().export(review: review, prepared: prepared, volume: { volume }, report: report)
        }
    }

    @Test func copiesAndVerifiesThenReusesMatchingFiles() async throws {
        let fixture = try Fixture()
        var phases: [SDExportProgress.Phase] = []
        try await fixture.run { phases.append($0.phase) }
        #expect(phases == [.checking, .checking, .copying, .copying, .verifying, .verifying])
        #expect(try Data(contentsOf: fixture.output) == fixture.bytes)
        phases = []
        try await fixture.run { phases.append($0.phase) }
        #expect(phases == [.checking, .checking, .verifying, .verifying])
    }

    @Test func laterConflictPreventsAnyWrite() async throws {
        let fixture = try Fixture()
        let conflict = fixture.root.appending(path: "Notes/two.txt")
        try FileManager.default.createDirectory(at: conflict.deletingLastPathComponent(), withIntermediateDirectories: false)
        let original = Data(repeating: 3, count: fixture.bytes.count)
        try original.write(to: conflict)
        await #expect(throws: SDExportError.conflict) { try await fixture.run() }
        #expect(!FileManager.default.fileExists(atPath: fixture.output.path))
        #expect(try Data(contentsOf: conflict) == original)
    }

    @Test func verificationCatchesSameSizeChange() async throws {
        let fixture = try Fixture()
        let output = fixture.output
        let changed = Data(repeating: 0, count: fixture.bytes.count)
        await #expect(throws: SDExportError.verification) {
            try await fixture.run { progress in
                if progress.phase == .verifying && progress.index == 0 {
                    do { try changed.write(to: output) } catch { Issue.record(error) }
                }
            }
        }
    }

    @Test func stagedChangesStopBeforeAnyPublication() async throws {
        let fixture = try Fixture()
        let changed = fixture.prepared.attempt.output.appending(path: "Notes/two.txt")
        try Data(repeating: 2, count: fixture.bytes.count).write(to: changed)
        await #expect(throws: SDExportError.invalid) { try await fixture.run() }
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.root.path).isEmpty)
    }

    @Test func lateArrivalCannotBeReplaced() async throws {
        let fixture = try Fixture()
        let path = fixture.output
        let original = Data("kept".utf8)
        await #expect(throws: SDExportError.conflict) {
            try await fixture.run { progress in
                if progress.phase == .copying && progress.index == 0 {
                    do {
                        try FileManager.default.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: false)
                        try original.write(to: path, options: .withoutOverwriting)
                    } catch { Issue.record(error) }
                }
            }
        }
        #expect(try Data(contentsOf: path) == original)
        #expect(try FileManager.default.contentsOfDirectory(atPath: path.deletingLastPathComponent().path) == ["one.txt"])
    }

    @Test func cardChangeBetweenFilesStopsPublication() async throws {
        let fixture = try Fixture()
        let provider = MutableDiskMetadataProvider(metadata: fixture.review.volume)
        let replacement = Fixture.volume(fixture.root, uuid: "replacement")
        await #expect(throws: SDExportError.unavailable) {
            try await SDExportService().export(review: fixture.review, prepared: fixture.prepared) {
                try #require(provider.metadata)
            } report: { update in
                if update.phase == .copying && update.index == 1 { provider.metadata = replacement }
            }
        }
        #expect(try Data(contentsOf: fixture.output) == fixture.bytes)
        #expect(!FileManager.default.fileExists(atPath: fixture.root.appending(path: "Notes/two.txt").path))
    }

    @Test func mixedSelectionCannotExportAPartialResult() async throws {
        let fixture = try Fixture()
        let current = fixture.review.volume
        let extra = PreparedFileReview.Group(id: .publicRecipe("unverified"), name: "Other", files: fixture.prepared.files)
        let review = PreparedFileReview(volume: current, groups: fixture.review.groups + [extra])
        await #expect(throws: SDExportError.invalid) {
            try await SDExportService().export(review: review, prepared: fixture.prepared,
                                               volume: { current }, report: { _ in })
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.root.path).isEmpty)
    }

    @Test func linkParentIsRejected() async throws {
        let fixture = try Fixture()
        let outside = try PreparationAttempt()
        try FileManager.default.createSymbolicLink(at: fixture.root.appending(path: "Notes"), withDestinationURL: outside.directory)
        await #expect(throws: SDExportError.conflict) { try await fixture.run() }
        #expect(try FileManager.default.contentsOfDirectory(atPath: outside.directory.path).isEmpty)
    }

    @Test func changedCardSpaceOrFormatStopsBeforeWriting() async throws {
        let fixture = try Fixture()
        let root = fixture.root
        for current in [Fixture.volume(root, uuid: "B"), Fixture.volume(root, free: 1),
                        Fixture.volume(root, format: "msdos"), Fixture.volume(root, internalDisk: true),
                        Fixture.volume(root, internalDisk: nil)] {
            await #expect(throws: SDExportError.self) {
                try await SDExportService().export(review: fixture.review, prepared: fixture.prepared,
                                                   volume: { current }, report: { _ in })
            }
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }

    @Test func cancellationLeavesCompletedFilesAndRetryVerifiesAll() async throws {
        let fixture = try Fixture()
        let task = Task {
            try await fixture.run { update in
                if update.phase == .copying && update.index == 1 {
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try Data(contentsOf: fixture.output) == fixture.bytes)
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.output.deletingLastPathComponent().path) == ["one.txt"])
        try await fixture.run()
    }

    #if DEBUG
    private struct SampleDownload: HomebrewPreparationExecutor {
        let prepared: PreparedHomebrew

        func perform(
            _ action: HomebrewPreparationAction, for option: HomebrewOption,
            update: @escaping @MainActor (PreparationUpdate) -> Void
        ) async {
            guard action == .download else { return }
            update(.prepared(prepared, .downloadCompleted))
        }
    }

    @Test func downloadOffersDirectWriteWithoutOpeningZIPDetails() async throws {
        let fixture = try Fixture()
        let dashboard = HomebrewDashboardController(preparationExecutor: SampleDownload(prepared: fixture.prepared))
        let session = WorkflowSessionController(homebrewDashboardController: dashboard)
        session.sdSelectionController.selectSimulatedCard()
        session.goForward()
        let option = try #require(dashboard.visibleOptions.first { $0.id == .builtIn(.hackMii) })
        dashboard.setOption(option, isSelected: true)
        #expect(dashboard.archiveContents(for: option) == nil)
        #expect(session.bottomBarState.configuration.contextualActions.map(\.titleKey) == ["chooseHomebrew.download.button"])
        await dashboard.perform(.download)
        let write = try #require(session.bottomBarState.configuration.contextualActions.first)
        #expect(write.titleKey == "export.write")
        #expect(session.bottomBarState.configuration.defaultAction == nil)
        let root = try #require(session.sdSelectionController.selectedVolumeURL)
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
        write.perform()
        for await state in session.$exportState.values where !state.isWorking {
            #expect(state == .verified)
            break
        }
        #expect(try Data(contentsOf: root.appending(path: "Notes/one.txt")) == fixture.bytes)
        #expect(session.coordinator.selectedItem == .fixed(.chooseItems))
        #expect(session.bottomBarState.configuration.contextualActions.map(\.titleKey) == ["workflow.finished.restart"])
        #expect(dashboard.archiveContents(for: option)?.count == 2)
        dashboard.setOption(option, isSelected: false)
        #expect(dashboard.archiveContents(for: option) == nil)
        #expect(session.exportState == .idle)
    }

    @Test func dashboardWritesAndVerifiesWithoutOpeningAnotherStep() async throws {
        let fixture = try Fixture()
        var store = HomebrewPreparationStateStore()
        store.publish(fixture.prepared, for: .builtIn(.hackMii))
        let dashboard = HomebrewDashboardController(preparationStateStore: store)
        let session = WorkflowSessionController(homebrewDashboardController: dashboard)
        session.sdSelectionController.selectSimulatedCard()
        session.goForward()
        let option = try #require(dashboard.visibleOptions.first { $0.id == .builtIn(.hackMii) })
        dashboard.setOption(option, isSelected: true)
        let first = try #require(session.fileReview)
        #expect(dashboard.archiveContents(for: option) == fixture.prepared.files)
        #expect(session.bottomBarState.configuration.contextualActions.map(\.titleKey) == ["export.write"])
        #expect(!session.bottomBarState.showsNext)
        session.goBack()
        session.goForward()
        let review = try #require(session.fileReview)
        #expect(first.id != review.id)
        #expect(session.writeAndVerify(reviewID: first.id) == nil)
        let task = try #require(session.writeAndVerify(reviewID: review.id))
        #expect(session.writeAndVerify(reviewID: review.id) == nil)
        #expect(!session.bottomBarState.canGoForward)
        #expect(session.bottomBarState.configuration.contextualActions.map(\.titleKey) == ["export.cancel"])
        #expect(session.bottomBarState.isWriting)
        session.goBack()
        #expect(session.coordinator.selectedItem == .fixed(.chooseItems))
        await task.value
        #expect(session.exportState == .verified)
        #expect(dashboard.status(for: option) == .saved)
        #expect(try Data(contentsOf: review.volume.volumeURL.appending(path: "Notes/one.txt")) == fixture.bytes)
        #expect(!session.bottomBarState.canGoForward)
        #expect(!session.bottomBarState.showsNext)
        #expect(session.coordinator.selectedItem == .fixed(.chooseItems))
        #expect(session.coordinator.isCompleted(.fixed(.chooseItems)))
        #expect(dashboard.archiveContents(for: option) == fixture.prepared.files)
        #expect(dashboard.preparedPayloadURL(for: option) == nil)
        #expect(session.fileReview?.fileCount == 2)
        let restart = try #require(session.bottomBarState.configuration.contextualActions.first)
        restart.perform()
        #expect(session.coordinator.selectedItem == .fixed(.sdCardSelection))
        #expect(session.fileReview == nil)
        #expect(dashboard.archiveContents(for: option) == nil)
        #expect(!FileManager.default.fileExists(atPath: review.volume.volumeURL.path))
    }
    #endif
}
