//
//  SDCardVolumeChangeTests.swift
//  Homebrew Assistant Tests
//
//  Purpose: Verifies that a selected SD card is judged again after it changes,
//  and that scoped access never outlives an approved selection.
//  Covers: Rejected filesystems, a card that disappears, returns, is replaced, or
//  becomes read-only after selection, and starting and releasing scoped access.
//  Does not cover: Native Disk Arbitration lookup, native security-scoped
//  resource calls, telling apart two valid cards mounted at the same path,
//  workflow navigation, or writes.
//

import Foundation
import Testing
@testable import Homebrew_Assistant

@MainActor
struct SDCardVolumeChangeTests {
    private let volumeURL = URL(fileURLWithPath: "/Volumes/TestSD")
    private let disk = MutableDiskMetadataProvider(metadata: nil)
    private let access = FakeSecurityScopedAccessSessionFactory()
    private let controller: SDSelectionController

    init() {
        controller = SDSelectionController(
            scopedAccessManager: ScopedAccessManager(accessSessionFactory: access),
            sdCardValidationService: SDCardValidationService(metadataProvider: disk),
            diskUtilityOpener: FakeDiskUtilityOpener()
        )
    }

    // MARK: Filesystems

    @Test(arguments: [nil, "", "apfs", "exfat", "hfs", "ntfs"])
    func secureDigitalWithAnotherFilesystemIsRejected(fileSystemType: String?) {
        let metadata = secureDigitalMetadata(fileSystemType: fileSystemType)
        disk.metadata = metadata

        let readiness = SDCardValidationService(metadataProvider: disk).readiness(for: volumeURL)

        #expect(readiness == .unavailable(reason: .unsupportedFileSystem, metadata: metadata))
    }

    // MARK: Changes after selection

    @Test func removedCardIsNoLongerReadyAndReleasesAccess() {
        selectReadyCard()

        disk.metadata = nil
        controller.revalidateSelectedVolume()

        #expect(controller.readiness == .unavailable(reason: .metadataUnavailable))
        #expect(controller.actionState == .needsSelection)
        expectNoAccess()
    }

    @Test func returnedCardIsReadyAgainWithNewAccess() {
        selectReadyCard()
        disk.metadata = nil
        controller.revalidateSelectedVolume()

        disk.metadata = readySecureDigitalMetadata(for: volumeURL)
        controller.revalidateSelectedVolume()

        #expect(controller.actionState == .ready)
        expectOnlyAccess(to: volumeURL)
    }

    @Test func otherDeviceAtTheSamePathIsRejected() {
        selectReadyCard()

        let usbDrive = DiskVolumeMetadata(
            volumeURL: volumeURL,
            protocolName: "USB",
            fileSystemType: "msdos",
            isWritable: true,
            isRemovable: true,
            isEjectable: true,
            isInternal: false
        )
        disk.metadata = usbDrive
        controller.revalidateSelectedVolume()

        #expect(controller.readiness == .unavailable(reason: .notSecureDigital, metadata: usbDrive))
        #expect(controller.actionState == .needsSelection)
        expectNoAccess()
    }

    @Test func cardThatBecomesReadOnlyIsRejected() {
        selectReadyCard()

        let lockedCard = secureDigitalMetadata(fileSystemType: "msdos", isWritable: false)
        disk.metadata = lockedCard
        controller.revalidateSelectedVolume()

        #expect(controller.readiness == .unavailable(reason: .notWritable, metadata: lockedCard))
        #expect(controller.actionState == .needsSelection)
        expectNoAccess()
    }

    @Test func accessDeniedOnRecheckClearsTheSelection() {
        selectReadyCard()

        access.grantsAccess = false
        controller.revalidateSelectedVolume()

        #expect(controller.selectedDrive == nil)
        #expect(controller.readiness == nil)
        #expect(controller.selectionErrorMessage == String(localized: "sdSelection.error.scopedAccessFailed"))
        #expect(controller.actionState == .needsSelection)
        expectNoAccess()
    }

    // MARK: Scoped access

    @Test func selectingAReadyCardStartsAccessOnceForThatVolume() {
        selectReadyCard()

        #expect(access.sessions.count == 1)
        expectOnlyAccess(to: volumeURL)
    }

    @Test func rejectedVolumeKeepsNoAccess() {
        disk.metadata = secureDigitalMetadata(fileSystemType: "apfs")
        controller.handleVolumeSelection(.success([volumeURL]))

        #expect(controller.selectedDrive?.volumeURL == volumeURL)
        expectNoAccess()
    }

    @Test func deniedAccessExplainsTheFailureAndSelectsNothing() {
        access.grantsAccess = false
        disk.metadata = readySecureDigitalMetadata(for: volumeURL)
        controller.handleVolumeSelection(.success([volumeURL]))

        #expect(controller.selectedDrive == nil)
        #expect(controller.readiness == nil)
        #expect(controller.selectionErrorMessage == String(localized: "sdSelection.error.scopedAccessFailed"))
        #expect(controller.actionState == .needsSelection)
        #expect(access.sessions.isEmpty)
    }

    @Test func choosingAnotherCardReleasesTheFirst() {
        selectReadyCard()

        let otherURL = URL(fileURLWithPath: "/Volumes/OtherSD")
        disk.metadata = readySecureDigitalMetadata(for: otherURL)
        controller.handleVolumeSelection(.success([otherURL]))

        expectOnlyAccess(to: otherURL)
    }

    @Test func repeatedChecksHoldOneAccessAtATime() {
        selectReadyCard()

        controller.revalidateSelectedVolume()
        controller.revalidateSelectedVolume()

        #expect(controller.actionState == .ready)
        expectOnlyAccess(to: volumeURL)
    }

    @Test func resetReleasesAccess() {
        selectReadyCard()

        controller.reset()

        #expect(controller.selectedDrive == nil)
        expectNoAccess()
    }

    // MARK: Helpers

    private func selectReadyCard() {
        disk.metadata = readySecureDigitalMetadata(for: volumeURL)
        controller.handleVolumeSelection(.success([volumeURL]))
        #expect(controller.actionState == .ready)
    }

    private func secureDigitalMetadata(
        fileSystemType: String?,
        isWritable: Bool = true
    ) -> DiskVolumeMetadata {
        DiskVolumeMetadata(
            volumeURL: volumeURL,
            protocolName: "Secure Digital",
            fileSystemType: fileSystemType,
            isWritable: isWritable,
            isRemovable: true,
            isEjectable: true,
            isInternal: false
        )
    }

    /// Every session that was started has been stopped, and only once.
    private func expectNoAccess(sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(!access.sessions.isEmpty, sourceLocation: sourceLocation)
        #expect(access.sessions.allSatisfy { $0.stopCallCount == 1 }, sourceLocation: sourceLocation)
        #expect(controller.selectedVolumeURL == nil, sourceLocation: sourceLocation)
        #expect(!controller.scopedAccessManager.isAccessingSelectedVolume, sourceLocation: sourceLocation)
    }

    /// One session is open, for this volume; every earlier one was stopped once.
    private func expectOnlyAccess(to url: URL, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(access.activeSessions.map(\.volumeURL) == [url], sourceLocation: sourceLocation)
        #expect(access.sessions.dropLast().allSatisfy { $0.stopCallCount == 1 }, sourceLocation: sourceLocation)
        #expect(controller.selectedVolumeURL == url, sourceLocation: sourceLocation)
        #expect(controller.scopedAccessManager.isAccessingSelectedVolume, sourceLocation: sourceLocation)
    }
}
