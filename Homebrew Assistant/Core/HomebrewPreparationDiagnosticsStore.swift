//
//  HomebrewPreparationDiagnosticsStore.swift
//  Homebrew Assistant
//
//  Created by Ryan Fahlsing on 5/18/26.
//

import Combine
import Foundation
import OSLog

nonisolated struct HomebrewPreparationDiagnosticEvent: Equatable, Sendable {
    let date: Date
    let optionID: HomebrewOption.ID?
    let optionName: String?
    let action: HomebrewPreparationDiagnosticAction
}

nonisolated enum HomebrewPreparationDiagnosticAction: String, Equatable, Sendable {
    case exportStarted, exportFailed, exportCancelled, exportVerified
    case downloadRequested, browserOpened, generatedArchiveSelectionRequested
    case generatedArchiveSelectionCancelled, generatedArchiveValidationFailed, generatedArchiveStored
    case extractionStarted, extractionCompleted, extractionFailed, downloadCompleted, downloadFailed
}

@MainActor
protocol HomebrewPreparationDiagnosticsRecording: AnyObject {
    func record(_ event: HomebrewPreparationDiagnosticEvent)
}

@MainActor
final class HomebrewPreparationDiagnosticsStore: ObservableObject, HomebrewPreparationDiagnosticsRecording {
    @Published private(set) var events: [HomebrewPreparationDiagnosticEvent]

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "HomebrewAssistant",
        category: "HomebrewPreparation"
    )

    init(events: [HomebrewPreparationDiagnosticEvent] = []) {
        self.events = events
    }

    func discardEvents(for id: HomebrewOption.ID) {
        events.removeAll { $0.optionID == id }
    }

    func reset() { events.removeAll() }

    func record(_ event: HomebrewPreparationDiagnosticEvent) {
        events.append(event)
        logger.info("\(event.action.rawValue, privacy: .public)")
    }
}

extension HomebrewPreparationDiagnosticsRecording {
    func record(
        action: HomebrewPreparationDiagnosticAction,
        option: HomebrewOption? = nil,
        date: Date = Date()
    ) {
        record(
            HomebrewPreparationDiagnosticEvent(
                date: date,
                optionID: option?.id,
                optionName: option?.name,
                action: action
            )
        )
    }
}
