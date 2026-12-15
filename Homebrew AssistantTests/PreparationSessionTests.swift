// Exercise the production staging and ZIP reader with temporary fixtures only.
import Foundation
import Testing
import ZIPFoundation
@testable import Homebrew_Assistant

@MainActor
extension HomebrewDashboardControllerTests {
    @Test func separateWindowsOwnSeparateFiles() async throws {
        let first = downloadableHackMiiController()
        let second = downloadableHackMiiController()
        let option = try requireHackMiiOption(in: first)
        for controller in [first, second] {
            select(option, in: controller)
            await controller.perform(.download)
        }
        let one = try #require(first.preparedPayloadURL(for: option))
        let two = try #require(second.preparedPayloadURL(for: option))
        #expect(one != two)
        deselect(option, in: first)
        #expect(!FileManager.default.fileExists(atPath: one.path))
        #expect(FileManager.default.fileExists(atPath: two.path))
        let fresh = WorkflowSessionController().homebrewDashboardController
        #expect(fresh.status(for: option) == .notSelected)
        second.endSession()
        #expect(!FileManager.default.fileExists(atPath: two.path))
    }

    @Test func lateCompletionCannotReplaceNewSelection() async throws {
        let service = SuspendedPreparation()
        let controller = HomebrewDashboardController(preparationExecutor: service)
        let option = try requireHackMiiOption(in: controller)
        select(option, in: controller)
        let first = Task { await controller.perform(.download) }
        var starts = service.started.stream.makeAsyncIterator()
        _ = await starts.next()
        deselect(option, in: controller)
        select(option, in: controller)
        await controller.perform(.download)
        service.finishFirst()
        await first.value
        #expect(controller.status(for: option) == .failed(message: "new"))
        #expect(controller.preparedPayloadURL(for: option) == nil)
    }

    @Test func cancellingWorkReenablesDownload() async throws {
        let service = SuspendedPreparation()
        let controller = HomebrewDashboardController(preparationExecutor: service)
        let option = try requireHackMiiOption(in: controller)
        select(option, in: controller)
        let pending = Task { await controller.perform(.download) }
        var starts = service.started.stream.makeAsyncIterator()
        _ = await starts.next()
        pending.cancel()
        service.finishFirst()
        await pending.value
        #expect(controller.actionState == .readyToDownload)
        #expect(controller.preparedPayloadURL(for: option) == nil)
    }

    @Test func importingUsesPrivateSnapshot() async throws {
        let source = try makeWilbrandArchive()
        defer { try? FileManager.default.removeItem(at: source.deletingLastPathComponent()) }
        let attempt = try PreparationAttempt()
        try await attempt.importArchive(from: source)
        try Data().write(to: source)
        let result = try await ZIPFoundationHomebrewArchiveExtractor().extractArchive(
            in: attempt, for: HomebrewOption(definition: WilbrandHomebrewDefinition.definition)
        )
        #expect(result.files == ["private/wii/title/HAEA/content.bin"])
        let bytes = try Data(contentsOf: result.attempt.output.appending(path: result.files[0]))
        #expect(bytes == Data("message".utf8))
    }

    @Test func archiveBudgetsRejectBeforePublication() async throws {
        let archive = try makeWilbrandArchive()
        defer { try? FileManager.default.removeItem(at: archive.deletingLastPathComponent()) }
        for reader in [ZIPFoundationHomebrewArchiveExtractor(maximumEntries: 0),
                       ZIPFoundationHomebrewArchiveExtractor(maximumExpandedBytes: 2)] {
            let controller = wilbrandController(
                generatedArchiveSelector: FakeGeneratedArchiveSelector(selectedArchiveURL: archive),
                archiveExtractor: reader
            )
            let option = try requireWilbrandOption(in: controller)
            select(option, in: controller)
            await controller.perform(.setUp(optionName: option.name))
            await controller.perform(.chooseGeneratedArchive)
            #expect(controller.actionState == .failed)
            #expect(controller.extractedPayloadDirectoryURL(for: option) == nil)
        }
    }

    @Test func onlyExpectedNonemptyFilesQualify() async throws {
        for name in ["boot.elf", "notes.txt", "empty"] {
            let attempt = try PreparationAttempt()
            let source = attempt.directory.appending(path: "source")
            try FileManager.default.createDirectory(at: source, withIntermediateDirectories: false)
            if name != "empty" {
                try Data("fixture".utf8).write(to: source.appending(path: name))
            } else {
                try FileManager.default.createDirectory(at: source.appending(path: "private/wii/title"), withIntermediateDirectories: true)
            }
            try FileManager.default.zipItem(at: source, to: attempt.archive, shouldKeepParent: false)
            let reader = ZIPFoundationHomebrewArchiveExtractor()
            let definition = name == "empty" ? WilbrandHomebrewDefinition.definition : HackMiiHomebrewDefinition.definition
            let option = HomebrewOption(definition: definition)
            if name == "boot.elf" {
                let result = try await reader.extractArchive(in: attempt, for: option)
                #expect(result.files == ["boot.elf"])
            } else {
                await #expect(throws: CocoaError.self) {
                    try await reader.extractArchive(in: attempt, for: option)
                }
            }
        }
    }

    @Test func onlyApprovedFinalURLAndStatusAreAccepted() throws {
        let url = try #require(URL(string: "https://example.com/file.zip"))
        for code in [200, 206, 302] {
            let response = try #require(HTTPURLResponse(url: url, statusCode: code, httpVersion: nil, headerFields: nil))
            if code == 200 { try PayloadTransferPolicy.validate(response, expected: url) }
            else { #expect(throws: HomebrewDownloadError.self) { try PayloadTransferPolicy.validate(response, expected: url) } }
            #expect(throws: HomebrewDownloadError.self) {
                try PayloadTransferPolicy.validate(response, expected: url.appending(path: "other"))
            }
        }
    }
}

@MainActor
private final class SuspendedPreparation: HomebrewPreparationExecutor {
    let started = AsyncStream<Void>.makeStream()
    private var pending: CheckedContinuation<Void, Never>?

    func perform(
        _ action: HomebrewPreparationAction, for option: HomebrewOption,
        update: @escaping @MainActor (PreparationUpdate) -> Void
    ) async {
        if pending != nil {
            update(.status(.failed(message: "new"), .downloadFailed))
            return
        }
        update(.status(.downloading(progress: 0), .downloadStarted))
        await withCheckedContinuation { continuation in
            pending = continuation
            started.continuation.yield(())
        }
        update(.status(.failed(message: "old"), .downloadFailed))
    }

    func finishFirst() {
        pending?.resume()
        pending = nil
    }
}
