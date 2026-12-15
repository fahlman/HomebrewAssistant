// A workspace is unique to one attempt. Only a completed result keeps it alive.
import Foundation

nonisolated final class PreparationAttempt: Sendable {
    static let maximumArchiveBytes = 64 * 1024 * 1024

    let directory: URL
    var archive: URL { directory.appending(path: "input.zip") }
    var output: URL { directory.appending(path: "files", directoryHint: .isDirectory) }

    init(parent: URL = FileManager.default.temporaryDirectory) throws {
        let url = parent.resolvingSymlinksInPath().appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: url, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700]
        )
        directory = url
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }

    @concurrent
    func importArchive(from source: URL) async throws {
        let values = try source.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink == false,
              let size = values.fileSize, (1...Self.maximumArchiveBytes).contains(size) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        try Data().write(to: archive, options: .withoutOverwriting)
        let destination = try FileHandle(forWritingTo: archive)
        var closed = false
        defer { if !closed { try? destination.close() } }
        var remaining = size
        while let chunk = try input.read(upToCount: 64 * 1024), !chunk.isEmpty {
            try Task.checkCancellation()
            guard chunk.count <= remaining else { throw CocoaError(.fileReadCorruptFile) }
            try destination.write(contentsOf: chunk)
            remaining -= chunk.count
        }
        guard remaining == 0 else { throw CocoaError(.fileReadCorruptFile) }
        try destination.close()
        closed = true
    }
}

nonisolated struct PreparedHomebrew: Sendable {
    let attempt: PreparationAttempt
    let files: [PreparedFile]
}

nonisolated struct PreparedFile: Equatable, Sendable {
    let path: String
    let byteCount: Int64
    let sha256: Data
}
