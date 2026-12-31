// The simulator owns its directory. No picker path or launch argument can select it.
#if DEBUG
import Foundation

final class SimulatedSDCard {
    private let storage: PreparationAttempt
    private let identity: NSObject
    let url: URL

    init() throws {
        let storage = try PreparationAttempt()
        let url = storage.directory.resolvingSymlinksInPath()
        guard let identity = try url.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier as? NSObject else {
            throw CocoaError(.fileReadUnknown)
        }
        self.storage = storage
        self.url = url
        self.identity = identity
    }

    var metadata: DiskVolumeMetadata? {
        let fresh = URL(fileURLWithPath: url.path)
        guard let values = try? fresh.resourceValues(forKeys: [
            .fileResourceIdentifierKey, .isDirectoryKey, .isSymbolicLinkKey, .volumeAvailableCapacityKey
        ]), values.isDirectory == true, values.isSymbolicLink == false,
           let current = values.fileResourceIdentifier as? NSObject,
           identity.isEqual(current) else { return nil }
        let capacity: Int64 = 8_000_000_000
        return DiskVolumeMetadata(
            volumeURL: url, volumeUUID: url.lastPathComponent,
            displayName: String(localized: "sdSelection.simulated.name"),
            protocolName: "Secure Digital", fileSystemType: "fat32",
            totalCapacityBytes: capacity,
            availableCapacityBytes: min(capacity, Int64(values.volumeAvailableCapacity ?? 0)),
            isWritable: true, isRemovable: true, isInternal: false
        )
    }
}
#endif
