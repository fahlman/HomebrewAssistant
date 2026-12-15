//
//  HomebrewPreparationStateStore.swift
//  Homebrew Assistant
//
//  Purpose: Stores per-homebrew preparation state for dashboard-driven homebrew preparation.
//  Owns: Preparation status by homebrew option ID and session-only preparation
//  state cleanup, plus value models for preparation state transitions.
//  Does not own: Dashboard layout, filtering, sorting, homebrew selection,
//  downloads, verification, archive extraction, staging, SD card writes, or
//  workflow navigation, transition recording, or logging.
//  Uses: HomebrewPreparationStatus for display-ready preparation status values.
//

import Foundation

struct HomebrewPreparationStateStore {
    private enum Entry {
        case status(HomebrewPreparationStatus)
        case prepared(PreparedHomebrew)
    }

    private var entries: [HomebrewOption.ID: Entry] = [:]

    subscript(optionID: HomebrewOption.ID) -> HomebrewPreparationStatus {
        get {
            switch entries[optionID] {
            case .prepared: .readyToSave
            case .status(let status): status
            case nil: .notSelected
            }
        }
        set {
            precondition(newValue != .readyToSave, "Readiness requires a prepared result")
            entries[optionID] = .status(newValue)
        }
    }

    mutating func publish(_ result: PreparedHomebrew, for id: HomebrewOption.ID) {
        entries[id] = .prepared(result)
    }

    func prepared(for id: HomebrewOption.ID) -> PreparedHomebrew? {
        guard case .prepared(let result) = entries[id] else { return nil }
        return result
    }

    mutating func reset() { entries.removeAll() }

    mutating func removeStatus(for optionID: HomebrewOption.ID) {
        entries.removeValue(forKey: optionID)
    }

    mutating func removeStatuses(except allowedOptionIDs: Set<HomebrewOption.ID>) {
        entries = entries.filter { allowedOptionIDs.contains($0.key) }
    }
}

nonisolated struct HomebrewPreparationStateTransition: Equatable, Sendable {
    let optionID: HomebrewOption.ID
    let optionName: String
    let previousStatus: HomebrewPreparationStatus
    let newStatus: HomebrewPreparationStatus
    let reason: HomebrewPreparationStateTransitionReason
}

nonisolated enum HomebrewPreparationStateTransitionReason: Equatable, Sendable {
    case selected
    case deselected
    case downloadStarted
    case downloadProgressed
    case browserOpened
    case generatedArchiveImported
    case generatedArchiveImportCancelled
    case generatedArchiveImportFailed
    case downloadCompleted
    case downloadFailed
    case extractionStarted
    case extractionCompleted
    case extractionFailed
    case saveStarted
    case saveCompleted
    case saveFailed
}
