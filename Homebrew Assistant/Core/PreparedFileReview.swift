// A read-only summary of this window's preparation results. It carries no
// access to the staging directories and grants no permission to write.
import Foundation

nonisolated struct PreparedFileReview: Identifiable, Sendable {
    struct Group: Identifiable, Sendable, Equatable {
        let id: HomebrewOptionID
        let name: String
        let files: [PreparedFile]
    }

    let id = UUID()
    let volume: DiskVolumeMetadata
    let groups: [Group]
    let fileCount: Int
    let totalBytes: Int64

    init(volume: DiskVolumeMetadata, groups: [Group]) {
        self.volume = volume
        self.groups = groups
        self.fileCount = groups.reduce(0) { $0 + $1.files.count }
        self.totalBytes = groups.reduce(0) { total, group in
            total + group.files.reduce(0) { $0 + $1.byteCount }
        }
    }

    // A single archive already passed this check during preparation. Check
    // the union off the main actor because each group can have thousands of files.
    @concurrent
    func firstConflictingPath() async -> String? {
        guard groups.count > 1 else { return nil }
        let paths = PreparedPathIndex()
        for group in groups {
            for file in group.files {
                if Task.isCancelled { return nil }
                do {
                    try paths.insert(file.path, isDirectory: false)
                } catch {
                    return file.path
                }
            }
        }
        return nil
    }

    // Only the built-in download has a pinned source digest. Never export
    // unverified imports or silently omit items from a mixed selection.
    var isExportable: Bool {
        groups.count == 1 && groups.first?.id == .builtIn(.hackMii)
    }

    var exceedsAvailableSpace: Bool {
        guard let available = volume.availableCapacityBytes else { return false }
        return totalBytes > available
    }
}
