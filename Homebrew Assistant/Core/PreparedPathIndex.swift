// Apply the same path checks to a single ZIP and to the combined inventory.
import Foundation

// Track implicit folders too. A later explicit directory record is allowed,
// but two entries cannot disagree on the spelling or type of a destination.
nonisolated final class PreparedPathIndex {
    private var children: [String: PreparedPathIndex] = [:]
    private let name: String
    private enum Kind { case implicitDirectory, directory, file }
    private var kind: Kind = .implicitDirectory

    init(name: String = "") {
        self.name = name
    }

    func insert(_ path: String, isDirectory: Bool) throws {
        // Filenames are shown verbatim in review. Reject control characters,
        // direction overrides and line breaks that can disguise a filename.
        guard path.utf8.count <= 1024, !path.contains("\\"), !path.contains(":"),
              path.rangeOfCharacter(from: .controlCharacters) == nil,
              path.rangeOfCharacter(from: .newlines) == nil else {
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
                let child = PreparedPathIndex(name: String(part))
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
