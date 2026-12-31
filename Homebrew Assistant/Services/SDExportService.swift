// Verify every source and existing destination before creating directories.
// Read every final file back through a new handle before reporting success.
import CryptoKit
import Foundation

nonisolated enum SDExportError: String, Error {
    case unavailable, unsupported, invalid, conflict, space, io, verification, cancelled
}

nonisolated struct SDExportProgress: Equatable, Sendable {
    enum Phase: Int, Sendable { case checking, copying, verifying }
    let phase: Phase
    let path: String
    let index: Int
    let count: Int

    var fraction: Double {
        (Double(phase.rawValue) + Double(index) / Double(count)) / 3
    }
}

nonisolated struct SDExportService: Sendable {
    typealias VolumeCheck = @MainActor @Sendable () throws -> DiskVolumeMetadata
    typealias Report = @MainActor @Sendable (SDExportProgress) -> Void

    static func checkVolume(_ current: DiskVolumeMetadata, against reviewed: DiskVolumeMetadata) throws {
        guard current.volumeUUID?.isEmpty == false, current.volumeUUID == reviewed.volumeUUID,
              current.volumeURL == reviewed.volumeURL, current.volumeURL.isFileURL,
              current.isWritable, current.isInternal == false, current.protocolName == "Secure Digital",
              current.isRemovable == true || current.isEjectable == true else { throw SDExportError.unavailable }
        guard let format = current.fileSystemType?.lowercased(),
              ["fat32", "ms-dos fat32"].contains(format) else { throw SDExportError.unsupported }
    }

    @concurrent
    func export(
        review: PreparedFileReview, prepared: PreparedHomebrew,
        volume: VolumeCheck, report: Report
    ) async throws {
        guard review.isExportable, review.groups.first?.files == prepared.files,
              !prepared.files.isEmpty else { throw SDExportError.invalid }
        try Task.checkCancellation()
        let initial = try await volume()
        try Self.checkVolume(initial, against: review.volume)
        let target = try SDFileTree(initial.volumeURL)
        let source = try SDFileTree(prepared.attempt.output)
        let paths = PreparedPathIndex()
        var missing = Set<String>()
        var needed: Int64 = 0
        let files = prepared.files
        for (index, file) in files.enumerated() {
            try Task.checkCancellation()
            await report(.init(phase: .checking, path: file.path, index: index, count: files.count))
            do { try paths.insert(file.path, isDirectory: false) } catch { throw SDExportError.invalid }
            guard file.byteCount >= 0, file.byteCount <= Int64.max - needed,
                  file.sha256.count == SHA256.byteCount,
                  !file.path.split(separator: "/").contains(where: { $0.hasSuffix(".") || $0.hasSuffix(" ") }),
                  file.path.rangeOfCharacter(from: CharacterSet(charactersIn: "*?\"<>|")) == nil else {
                throw SDExportError.invalid
            }
            guard let input = try source.read(file), try matches(input, file) else { throw SDExportError.invalid }
            if let existing = try target.read(file) {
                guard try matches(existing, file) else { throw SDExportError.conflict }
            } else {
                missing.insert(file.path)
                needed += file.byteCount
            }
        }

        let refreshed = try await volume()
        try Self.checkVolume(refreshed, against: initial)
        guard let space = refreshed.availableCapacityBytes, space >= needed else { throw SDExportError.space }
        for (index, file) in files.enumerated() where missing.contains(file.path) {
            await report(.init(phase: .copying, path: file.path, index: index, count: files.count))
            try Task.checkCancellation()
            try Self.checkVolume(try await volume(), against: initial)
            try target.confirmRoot(initial.volumeURL)
            guard let input = try source.read(file) else { throw SDExportError.invalid }
            try target.publish(file) { output in
                guard try matches(input, file, copyingTo: output) else { throw SDExportError.invalid }
            }
        }

        for (index, file) in files.enumerated() {
            await report(.init(phase: .verifying, path: file.path, index: index, count: files.count))
            try Task.checkCancellation()
            do {
                guard let actual = try target.read(file), try matches(actual, file) else {
                    throw SDExportError.verification
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw SDExportError.verification
            }
        }
        try Self.checkVolume(try await volume(), against: initial)
        try target.confirmRoot(initial.volumeURL)
        try Task.checkCancellation()
    }

    private func matches(_ input: FileHandle, _ file: PreparedFile, copyingTo output: FileHandle? = nil) throws -> Bool {
        defer { try? input.close() }
        var hash = SHA256()
        var remaining = file.byteCount
        while let chunk = try input.read(upToCount: 64 * 1024), !chunk.isEmpty {
            try Task.checkCancellation()
            remaining -= Int64(chunk.count)
            guard remaining >= 0 else { return false }
            hash.update(data: chunk)
            try output?.write(contentsOf: chunk)
        }
        return remaining == 0 && Data(hash.finalize()) == file.sha256
    }
}
