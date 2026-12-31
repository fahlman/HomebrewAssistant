//
//  LocalizedTextTests.swift
//  Homebrew Assistant Tests
//
//  Purpose: Verifies that people read the text catalog's words, never a raw
//  localization key.
//  Covers: SD card selection text for every readiness result, SD card details,
//  Homebrew category titles, and built-in Homebrew names and descriptions.
//  Does not cover: Wording, translations other than the one the tests run in,
//  bottom-bar actions, or preparation status labels.
//

import Foundation
import Testing
@testable import Homebrew_Assistant

@MainActor
struct LocalizedTextTests {
    nonisolated struct CardStatus: Sendable {
        let readiness: SDCardReadiness?
        let messageKey: String
        let recoveryKey: String?
    }

    @Test(arguments: [
        CardStatus(
            readiness: nil,
            messageKey: "sdSelection.readiness.noValidSDCard",
            recoveryKey: "sdSelection.readiness.noValidSDCard.recovery"
        ),
        CardStatus(
            readiness: .unavailable(reason: .metadataUnavailable),
            messageKey: "sdSelection.readiness.metadataUnavailable",
            recoveryKey: nil
        ),
        CardStatus(
            readiness: .unavailable(reason: .notSecureDigital, metadata: metadata()),
            messageKey: "sdSelection.readiness.notSecureDigital",
            recoveryKey: "sdSelection.readiness.notSecureDigital.recovery"
        ),
        CardStatus(
            readiness: .unavailable(reason: .unsupportedFileSystem, metadata: metadata()),
            messageKey: "sdSelection.readiness.unsupportedFileSystem.short",
            recoveryKey: "sdSelection.readiness.unsupportedFileSystem.recovery"
        ),
        CardStatus(
            readiness: .unavailable(reason: .notWritable, metadata: metadata()),
            messageKey: "sdSelection.readiness.notWritable",
            recoveryKey: nil
        )
    ])
    func cardStatusComesFromTheCatalog(status: CardStatus) throws {
        let presentation = makePresentation(for: status.readiness)
        let message = try catalogText(status.messageKey)
        let recovery = try status.recoveryKey.map { try catalogText($0) }

        #expect(presentation.statusMessage == message)
        #expect(presentation.recoveryMessage == recovery)
    }

    @Test func readyCardStatusComesFromTheCatalog() throws {
        let presentation = makePresentation(for: .ready(Self.metadata()))
        let message = try catalogText("sdSelection.readiness.readyDrive%@", "Test SD")
        let recovery = try catalogText("sdSelection.readiness.ready.recovery")

        #expect(presentation.statusMessage == message)
        #expect(presentation.recoveryMessage == recovery)
    }

    @Test func missingCardNameComesFromTheCatalog() throws {
        let name = try catalogText("sdSelection.noValidSDCard.label")

        #expect(makePresentation(for: nil).displayName == name)
    }

    @Test func cardDetailsComeFromTheCatalog() throws {
        let titles = [
            try catalogText("sdSelection.metadata.media.label"),
            try catalogText("sdSelection.metadata.format.label"),
            try catalogText("sdSelection.metadata.freeSpace.label")
        ]
        let freeSpace = try catalogText(
            "sdSelection.metadata.freeSpace.value%@%@",
            ByteCountFormatter.string(fromByteCount: 16_000_000_000, countStyle: .file),
            ByteCountFormatter.string(fromByteCount: 32_000_000_000, countStyle: .file)
        )
        let unknown = try catalogText("sdSelection.metadata.unknown")

        let known = try #require(makePresentation(for: .ready(Self.metadata())).metadataRows)
        #expect(known.map(\.title) == titles)
        #expect(known.map(\.value) == ["Secure Digital", "FAT32", freeSpace])

        let missing = try #require(
            makePresentation(for: .unavailable(reason: .metadataUnavailable)).metadataRows
        )
        #expect(missing.map(\.title) == titles)
        #expect(missing.map(\.value) == [unknown, unknown, unknown])
    }

    @Test(arguments: HomebrewCategory.allCases)
    func categoryTitleComesFromTheCatalog(category: HomebrewCategory) throws {
        let key = switch category {
        case .apps: "chooseHomebrew.category.apps"
        case .exploits: "chooseHomebrew.category.exploits"
        case .installers: "chooseHomebrew.category.installers"
        case .utilities: "chooseHomebrew.category.utilities"
        case .wads: "chooseHomebrew.category.wads"
        }
        let title = try catalogText(key)

        #expect(category.title == title)
    }

    @Test(arguments: BuiltInHomebrewKind.allCases)
    func builtInHomebrewTextComesFromTheCatalog(kind: BuiltInHomebrewKind) throws {
        let option = try #require(
            BuiltInHomebrewCatalog().homebrewOptions.first { $0.source == .builtIn(kind) }
        )
        let (nameKey, summaryKey) = switch kind {
        case .wilbrand: ("workflow.internal.wilbrand.title", "chooseHomebrew.wilbrand.description")
        case .hackMii: ("workflow.internal.hackMii.title", "chooseHomebrew.hackMii.description")
        }
        let name = try catalogText(nameKey)
        let summary = try catalogText(summaryKey)

        #expect(option.name == name)
        #expect(option.summary == summary)
    }

    /// The app's own text for a key. `String(localized:)` can't stand in for this:
    /// for a missing key it returns the key, just as the app would.
    private func catalogText(
        _ key: String,
        _ values: any CVarArg...,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws -> String {
        let noText = "no text in the catalog"
        let text = Bundle.main.localizedString(forKey: key, value: noText, table: nil)
        try #require(text != noText && !text.isEmpty, "No text for \(key)", sourceLocation: sourceLocation)
        return values.isEmpty ? text : String(format: text, arguments: values)
    }

    private func makePresentation(for readiness: SDCardReadiness?) -> DriveSelectionPresentation {
        DriveSelectionPresentation(
            selectedDrive: readiness.map {
                SelectedDrive(volumeURL: URL(fileURLWithPath: "/Volumes/TestSD"), readiness: $0)
            }
        )
    }

    nonisolated private static func metadata() -> DiskVolumeMetadata {
        DiskVolumeMetadata(
            volumeURL: URL(fileURLWithPath: "/Volumes/TestSD"),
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
