// Test a failure after writing data, using only the executor's isolated directory.
import Foundation
import Testing
@testable import Homebrew_Assistant

private actor InterruptedExtraction: HomebrewArchiveExtracting {
    private(set) var directory: URL?

    func extractArchive(in attempt: PreparationAttempt, for option: HomebrewOption) async throws -> PreparedHomebrew {
        try FileManager.default.createDirectory(at: attempt.output, withIntermediateDirectories: false)
        try Data("partial".utf8).write(to: attempt.output.appending(path: "boot.elf"))
        directory = attempt.directory
        throw CocoaError(.fileWriteOutOfSpace)
    }
}

@MainActor
extension HomebrewDashboardControllerTests {
    @Test func interruptedExtractionLeavesNoReadyResultOrFiles() async throws {
        let extractor = InterruptedExtraction()
        let controller = downloadableHackMiiController(archiveExtractor: extractor)
        let option = try requireHackMiiOption(in: controller)
        select(option, in: controller)
        await controller.perform(.download)
        let recordedDirectory = await extractor.directory
        let directory = try #require(recordedDirectory)
        #expect(!FileManager.default.fileExists(atPath: directory.path))
        #expect(controller.actionState == .failed)
        #expect(controller.preparedPayloadURL(for: option) == nil)
        #expect(controller.extractedPayloadDirectoryURL(for: option) == nil)
        #expect(controller.preparationTransitions.last?.reason == .extractionFailed)
    }
}
