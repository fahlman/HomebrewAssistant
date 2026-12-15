// The only archive reader. Validate the staged bytes and emit regular files
// into an unpublished, per-attempt directory. No user paths reach the writer.
import Foundation
import ZIPFoundation

nonisolated protocol HomebrewArchiveExtracting: Sendable {
    func extractArchive(in attempt: PreparationAttempt, for option: HomebrewOption) async throws -> PreparedHomebrew
}

nonisolated struct ZIPFoundationHomebrewArchiveExtractor: HomebrewArchiveExtracting {
    let maximumEntries: Int
    let maximumExpandedBytes: Int

    init(maximumEntries: Int = 4096, maximumExpandedBytes: Int = 256 * 1024 * 1024) {
        self.maximumEntries = maximumEntries
        self.maximumExpandedBytes = maximumExpandedBytes
    }

    @concurrent
    func extractArchive(in attempt: PreparationAttempt, for option: HomebrewOption) async throws -> PreparedHomebrew {
        let archive = try Archive(url: attempt.archive, accessMode: .read)
        var paths = Set<String>()
        var files: [(entry: Entry, path: String)] = []
        var remaining = maximumExpandedBytes
        var hasRequiredFile = false
        for entry in archive {
            try Task.checkCancellation()
            guard paths.count < maximumEntries, entry.type == .file || entry.type == .directory else {
                throw CocoaError(.fileReadCorruptFile)
            }
            var path = entry.path
            if entry.type == .directory, path.hasSuffix("/") { path.removeLast() }
            let parts = path.split(separator: "/", omittingEmptySubsequences: false)
            guard !path.contains("\\"), !path.contains(":"), !path.contains("\0"),
                  parts.count <= 64, parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }),
                  paths.insert(path.lowercased()).inserted else {
                throw CocoaError(.fileReadCorruptFile)
            }
            guard entry.type == .file else { continue }
            guard let size = Int(exactly: entry.uncompressedSize), size <= remaining else {
                throw CocoaError(.fileReadTooLarge)
            }
            remaining -= size
            files.append((entry, path))
            guard size > 0 else { continue }
            switch option.source {
            case .builtIn(.wilbrand):
                hasRequiredFile = hasRequiredFile || (parts.count >= 5 && path.lowercased().hasPrefix("private/wii/title/"))
            case .builtIn(.hackMii):
                hasRequiredFile = hasRequiredFile || parts.last?.lowercased() == "boot.elf"
            case .publicRecipe:
                throw CocoaError(.fileReadUnsupportedScheme)
            }
        }
        guard hasRequiredFile else { throw CocoaError(.fileReadCorruptFile) }

        let root = attempt.output
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        for (entry, path) in files {
            try Task.checkCancellation()
            let target = root.appendingPathComponent(path, isDirectory: false)
            guard target.standardizedFileURL.path.hasPrefix(root.standardizedFileURL.path + "/") else {
                throw CocoaError(.fileReadCorruptFile)
            }
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try extract(entry, from: archive, to: target)
        }
        try Task.checkCancellation()
        return PreparedHomebrew(attempt: attempt, files: files.map(\.path))
    }

    private func extract(_ entry: Entry, from archive: Archive, to target: URL) throws {
        try Data().write(to: target, options: .withoutOverwriting)
        let output = try FileHandle(forWritingTo: target)
        var closed = false
        defer { if !closed { try? output.close() } }
        var remaining = entry.uncompressedSize
        let checksum = try archive.extract(entry) { chunk in
            try Task.checkCancellation()
            guard UInt64(chunk.count) <= remaining else { throw CocoaError(.fileReadTooLarge) }
            try output.write(contentsOf: chunk)
            remaining -= UInt64(chunk.count)
        }
        guard remaining == 0, checksum == entry.checksum else { throw CocoaError(.fileReadCorruptFile) }
        try output.close()
        closed = true
    }
}
