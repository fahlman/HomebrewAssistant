// A read-only summary of this window's preparation results. It carries no
// access to the staging directories and grants no permission to write.
import Foundation

struct PreparedFileReview: Identifiable {
    struct Group: Identifiable {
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

    var exceedsAvailableSpace: Bool {
        guard let available = volume.availableCapacityBytes else { return false }
        return totalBytes > available
    }
}
