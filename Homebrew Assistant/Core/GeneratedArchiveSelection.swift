//
//  GeneratedArchiveSelection.swift
//  Homebrew Assistant
//
//  Purpose: Defines controlled user selection for browser-generated
//  homebrew ZIP archives.
//  Owns: The ZIP file picker boundary.
//  Does not own: Dashboard selection state, archive extraction, SD card writes,
//  workflow navigation, or view rendering.
//  Used by: HomebrewPreparationExecutor.
//

import AppKit
import Foundation
import UniformTypeIdentifiers

protocol GeneratedArchiveSelecting {
    func selectGeneratedArchive(for option: HomebrewOption) async throws -> URL?
}

struct AppKitGeneratedArchiveSelector: GeneratedArchiveSelecting {
    func selectGeneratedArchive(for option: HomebrewOption) async throws -> URL? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.zip]
        panel.prompt = String(localized: "chooseHomebrew.chooseGeneratedArchive.button")
        panel.message = String(localized: "chooseHomebrew.chooseGeneratedArchive.panelMessage")
        panel.directoryURL = FileManager.default.urls(
            for: .downloadsDirectory,
            in: .userDomainMask
        ).first

        let response = panel.runModal()
        guard response == .OK else {
            return nil
        }

        return panel.url
    }
}
