//
//  LocalizedTextTests.swift
//  Homebrew Assistant Tests
//
//  Purpose: Verifies that text people read never falls back to a raw
//  localization key.
//  Covers: SD card selection text for every readiness result, Homebrew category
//  titles, and built-in Homebrew names and descriptions.
//  Does not cover: Wording, translations other than the one the tests run in,
//  bottom-bar actions, or preparation status labels.
//

import Foundation
import Testing
@testable import Homebrew_Assistant

@MainActor
struct LocalizedTextTests {
    nonisolated private static let volumeURL = URL(fileURLWithPath: "/Volumes/TestSD")

    @Test(arguments: [
        nil,
        .ready(metadata()),
        .unavailable(reason: .metadataUnavailable),
        .unavailable(reason: .notSecureDigital, metadata: metadata()),
        .unavailable(reason: .unsupportedFileSystem, metadata: metadata()),
        .unavailable(reason: .notWritable, metadata: metadata())
    ] as [SDCardReadiness?])
    func sdCardSelectionShowsNoRawKeys(readiness: SDCardReadiness?) {
        let presentation = DriveSelectionPresentation(
            selectedDrive: readiness.map { SelectedDrive(volumeURL: Self.volumeURL, readiness: $0) }
        )

        expectReadable(presentation.displayName)
        expectReadable(presentation.statusMessage)
        if let recoveryMessage = presentation.recoveryMessage {
            expectReadable(recoveryMessage)
        }
        for row in presentation.metadataRows ?? [] {
            expectReadable(row.title)
            expectReadable(row.value)
        }
    }

    @Test(arguments: HomebrewCategory.allCases)
    func homebrewCategoryShowsNoRawKey(category: HomebrewCategory) {
        expectReadable(category.title)
    }

    @Test func builtInHomebrewShowsNoRawKeys() {
        let options = BuiltInHomebrewCatalog().homebrewOptions

        #expect(options.count == BuiltInHomebrewKind.allCases.count)
        for option in options {
            expectReadable(option.name)
            expectReadable(option.summary)
        }
    }

    /// A missing key is returned as is, such as "sdSelection.metadata.unknown".
    /// Unlike a key, a sentence never has a letter on both sides of a period.
    private func expectReadable(
        _ text: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(!text.isEmpty, sourceLocation: sourceLocation)
        #expect(!text.contains(/[A-Za-z]\.[A-Za-z]/), sourceLocation: sourceLocation)
    }

    nonisolated private static func metadata() -> DiskVolumeMetadata {
        DiskVolumeMetadata(
            volumeURL: volumeURL,
            localizedName: "Test SD",
            protocolName: "Secure Digital",
            fileSystemType: "msdos",
            totalCapacityBytes: 32_000_000_000,
            availableCapacityBytes: 16_000_000_000,
            isWritable: true,
            isRemovable: true,
            isEjectable: true,
            isInternal: false
        )
    }
}
