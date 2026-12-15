// Isolate ZIPFoundation here. Check the complete list of destinations before
// opening any output, then check size and CRC as each file is consumed.
import Foundation
import ZIPFoundation

nonisolated struct CheckedZIP {
    struct File {
        fileprivate let entry: Entry
        let path: String
        let byteCount: Int64
    }

    private let archive: Archive
    let files: [File]

    init(url: URL, requiring kind: BuiltInHomebrewKind, maximumEntries: Int, maximumExpandedBytes: Int) throws {
        let archive = try Archive(url: url, accessMode: .read)
        let paths = ZIPPathIndex()
        var files: [File] = []
        var remaining = maximumExpandedBytes
        for (index, entry) in archive.enumerated() {
            try Task.checkCancellation()
            guard index < maximumEntries, entry.type == .file || entry.type == .directory else {
                throw CocoaError(.fileReadCorruptFile)
            }
            var path = entry.path
            if entry.type == .directory, path.hasSuffix("/") { path.removeLast() }
            try paths.insert(path, isDirectory: entry.type == .directory)
            guard entry.type == .file else { continue }
            guard let size = Int(exactly: entry.uncompressedSize), size <= remaining else {
                throw CocoaError(.fileReadTooLarge)
            }
            remaining -= size
            files.append(File(entry: entry, path: path, byteCount: Int64(size)))
        }
        guard files.contains(where: { Self.isRequiredFile($0, for: kind) }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.archive = archive
        self.files = files
    }

    private static func isRequiredFile(_ file: File, for kind: BuiltInHomebrewKind) -> Bool {
        guard file.entry.uncompressedSize > 0 else { return false }
        let path = file.path.lowercased()
        let parts = path.split(separator: "/")
        switch kind {
        case .wilbrand:
            return parts.count >= 5 && path.hasPrefix("private/wii/title/")
        case .hackMii:
            return parts.last == "boot.elf"
        }
    }

    func read(_ file: File, consume: (Data) throws -> Void) throws {
        try Task.checkCancellation()
        var remaining = file.entry.uncompressedSize
        let checksum = try archive.extract(file.entry) { chunk in
            try Task.checkCancellation()
            guard UInt64(chunk.count) <= remaining else { throw CocoaError(.fileReadTooLarge) }
            try consume(chunk)
            remaining -= UInt64(chunk.count)
        }
        guard remaining == 0, checksum == file.entry.checksum else { throw CocoaError(.fileReadCorruptFile) }
    }
}

// Track implicit folders too. A later explicit directory record is allowed,
// but two entries cannot disagree on the spelling or type of a destination.
nonisolated final class ZIPPathIndex {
    private var children: [String: ZIPPathIndex] = [:]
    private let name: String
    private enum Kind { case implicitDirectory, directory, file }
    private var kind: Kind = .implicitDirectory

    init(name: String = "") {
        self.name = name
    }

    func insert(_ path: String, isDirectory: Bool) throws {
        guard path.utf8.count <= 1024, !path.contains("\\"), !path.contains(":"), !path.contains("\0") else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count <= 64 else { throw CocoaError(.fileReadCorruptFile) }
        var node = self
        for part in parts {
            guard node.kind != .file, !part.isEmpty, part != ".", part != "..", part.utf8.count <= 255 else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let key = part.folding(options: .caseInsensitive, locale: nil)
            if let child = node.children[key] {
                guard child.name.utf8.elementsEqual(part.utf8) else { throw CocoaError(.fileReadCorruptFile) }
                node = child
            } else {
                let child = ZIPPathIndex(name: String(part))
                node.children[key] = child
                node = child
            }
        }
        guard node.kind == .implicitDirectory, isDirectory || node.children.isEmpty else {
            throw CocoaError(.fileReadCorruptFile)
        }
        node.kind = isDirectory ? .directory : .file
    }
}
