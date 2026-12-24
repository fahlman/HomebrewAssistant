// Exercise the production staging and ZIP reader with temporary fixtures only.
import Foundation
import CryptoKit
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
        #expect(first.archiveContents(for: option)?.map(\.path) == ["fixture"])
        deselect(option, in: first)
        #expect(first.archiveContents(for: option) == nil)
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
        let result = try await StagedHomebrewArchiveExtractor().extractArchive(
            in: attempt, for: HomebrewOption(definition: WilbrandHomebrewDefinition.definition)
        )
        #expect(result.files.map(\.path) == ["private/wii/title/HAEA/content.bin"])
        let bytes = try Data(contentsOf: result.attempt.output.appending(path: result.files[0].path))
        #expect(bytes == Data("message".utf8))
    }

    @Test func archiveBudgetsRejectBeforePublication() async throws {
        let archive = try makeWilbrandArchive()
        defer { try? FileManager.default.removeItem(at: archive.deletingLastPathComponent()) }
        for reader in [StagedHomebrewArchiveExtractor(maximumEntries: 0),
                       StagedHomebrewArchiveExtractor(maximumExpandedBytes: 2)] {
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
            #expect(controller.archiveContents(for: option) == nil)
        }
    }

    @Test func archivePathsMustAgreeOnFolderTypeAndSpelling() throws {
        for (first, second) in [
            ("notes", "notes/file"), ("notes/file", "notes"),
            ("notes/file", "Notes/other"), ("notes/file", "notes/FILE"),
            ("notes/file", "notes/file"), ("café/a", "cafe\u{301}/b")
        ] {
            let paths = PreparedPathIndex()
            try paths.insert(first, isDirectory: false)
            #expect(throws: CocoaError.self) { try paths.insert(second, isDirectory: false) }
        }
    }

    @Test func explicitDirectoryCanFollowItsContentsOnlyOnce() throws {
        let paths = PreparedPathIndex()
        try paths.insert("notes/one", isDirectory: false)
        try paths.insert("notes", isDirectory: true)
        try paths.insert("notes/two", isDirectory: false)
        #expect(throws: CocoaError.self) { try paths.insert("notes", isDirectory: true) }
        #expect(throws: CocoaError.self) { try paths.insert("notes", isDirectory: false) }
    }

    @Test func archivePathsHaveBoundedComponentsAndDepth() throws {
        for path in [
            "", "/notes", "notes//file", "./file", "../file", "notes:file", "notes\\file",
            "notes\nfile", "notes\u{202e}file", "notes\u{2028}file", "notes\tfile",
            "notes\0file", String(repeating: "a", count: 256),
            String(repeating: "a/", count: 64) + "file",
            String(repeating: "abcdefghijklmnop/", count: 61) + "file"
        ] {
            #expect(throws: CocoaError.self) { try PreparedPathIndex().insert(path, isDirectory: false) }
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
            let reader = StagedHomebrewArchiveExtractor()
            let definition = name == "empty" ? WilbrandHomebrewDefinition.definition : HackMiiHomebrewDefinition.definition
            let option = HomebrewOption(definition: definition)
            if name == "boot.elf" {
                let result = try await reader.extractArchive(in: attempt, for: option)
                #expect(result.files == [PreparedFile(path: "boot.elf", byteCount: 7, sha256: Data(SHA256.hash(data: Data("fixture".utf8))))])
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
