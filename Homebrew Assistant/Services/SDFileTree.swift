// Descriptor-relative traversal keeps the writer on one filesystem and
// prevents a link or a replacement mount from redirecting an in-flight copy.
import Darwin
import Foundation

nonisolated struct SDFileTree {
    private let root: FileHandle
    private let identity: stat
    private static let directoryFlags = O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC

    init(_ url: URL) throws {
        let fd = open(url.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW_ANY)
        guard fd >= 0 else { throw SDExportError.unavailable }
        root = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        identity = try Self.info(root)
    }

    func confirmRoot(_ url: URL) throws {
        let current = try Self(url)
        guard current.identity.st_dev == identity.st_dev,
              current.identity.st_ino == identity.st_ino else { throw SDExportError.unavailable }
    }

    private static func info(_ file: FileHandle) throws -> stat {
        var info = stat()
        guard fstat(file.fileDescriptor, &info) == 0 else { throw SDExportError.io }
        return info
    }

    private func parent(of path: String, create: Bool) throws -> (FileHandle, String)? {
        let parts = path.components(separatedBy: "/")
        guard let name = parts.last, parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && !$0.contains("\0") })
        else { throw SDExportError.invalid }
        var directory = root
        for part in parts.dropLast() {
            try Task.checkCancellation()
            let fd = directory.fileDescriptor
            var next = openat(fd, part, Self.directoryFlags)
            if next < 0, errno == ENOENT {
                guard create else { return nil }
                guard mkdirat(fd, part, 0o700) == 0 || errno == EEXIST else { throw SDExportError.io }
                next = openat(fd, part, Self.directoryFlags)
            }
            guard next >= 0 else { throw SDExportError.conflict }
            directory = FileHandle(fileDescriptor: next, closeOnDealloc: true)
            guard try Self.info(directory).st_dev == identity.st_dev else { throw SDExportError.conflict }
        }
        return (directory, name)
    }

    func read(_ file: PreparedFile) throws -> FileHandle? {
        guard let (directory, name) = try parent(of: file.path, create: false) else { return nil }
        let fd = openat(directory.fileDescriptor, name, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
        if fd < 0, errno == ENOENT { return nil }
        guard fd >= 0 else { throw SDExportError.conflict }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        let info = try Self.info(handle)
        guard info.st_dev == identity.st_dev, info.st_mode & S_IFMT == S_IFREG,
              info.st_nlink == 1, info.st_size == file.byteCount else { throw SDExportError.conflict }
        return handle
    }

    func publish(_ file: PreparedFile, write: (FileHandle) throws -> Void) throws {
        guard let (directory, name) = try parent(of: file.path, create: true) else { throw SDExportError.io }
        let fd = directory.fileDescriptor
        defer { withExtendedLifetime(directory) {} }
        let temporary = ".hba-" + UUID().uuidString
        let output = openat(fd, temporary, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard output >= 0 else { throw SDExportError.io }
        var published = false
        defer { if !published { unlinkat(fd, temporary, 0) } }
        let handle = FileHandle(fileDescriptor: output, closeOnDealloc: true)
        try write(handle)
        try handle.synchronize()
        try handle.close()
        try Task.checkCancellation()
        // Never replace a file, even if it arrived after preflight.
        guard renameatx_np(fd, temporary, fd, name, UInt32(RENAME_EXCL)) == 0 else {
            throw errno == EEXIST ? SDExportError.conflict : SDExportError.io
        }
        published = true
    }
}
