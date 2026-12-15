// Write checked regular files into an unpublished, per-attempt directory.
import Foundation
import CryptoKit

nonisolated protocol HomebrewArchiveExtracting: Sendable {
    func extractArchive(in attempt: PreparationAttempt, for option: HomebrewOption) async throws -> PreparedHomebrew
}

nonisolated struct StagedHomebrewArchiveExtractor: HomebrewArchiveExtracting {
    let maximumEntries: Int
    let maximumExpandedBytes: Int

    init(maximumEntries: Int = 4096, maximumExpandedBytes: Int = 256 * 1024 * 1024) {
        self.maximumEntries = maximumEntries
        self.maximumExpandedBytes = maximumExpandedBytes
    }

    @concurrent
    func extractArchive(in attempt: PreparationAttempt, for option: HomebrewOption) async throws -> PreparedHomebrew {
        guard case .builtIn(let kind) = option.source else { throw CocoaError(.fileReadUnsupportedScheme) }
        let zip = try CheckedZIP(
            url: attempt.archive, requiring: kind,
            maximumEntries: maximumEntries, maximumExpandedBytes: maximumExpandedBytes
        )
        let root = attempt.output
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        var files: [PreparedFile] = []
        for file in zip.files {
            try Task.checkCancellation()
            let target = root.appendingPathComponent(file.path, isDirectory: false)
            guard target.standardizedFileURL.path.hasPrefix(root.standardizedFileURL.path + "/") else {
                throw CocoaError(.fileReadCorruptFile)
            }
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            let digest = try extract(file, from: zip, to: target)
            files.append(PreparedFile(path: file.path, byteCount: file.byteCount, sha256: digest))
        }
        try Task.checkCancellation()
        return PreparedHomebrew(attempt: attempt, files: files)
    }

    private func extract(_ file: CheckedZIP.File, from zip: CheckedZIP, to target: URL) throws -> Data {
        try Data().write(to: target, options: .withoutOverwriting)
        let output = try FileHandle(forWritingTo: target)
        var closed = false
        defer { if !closed { try? output.close() } }
        var hash = SHA256()
        try zip.read(file) { bytes in
            hash.update(data: bytes)
            try output.write(contentsOf: bytes)
        }
        try output.close()
        closed = true
        return Data(hash.finalize())
    }
}
