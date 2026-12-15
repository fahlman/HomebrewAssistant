//
//  HomebrewPreparationAction.swift
//  Homebrew Assistant
//
//  Purpose: Defines dashboard preparation action intents and execution seams for
//  selected homebrew.
//  Owns: Preparation action identity, bottom-bar button metadata for setup,
//  download, and save intents, executor protocol, default immediate executor,
//  and executor-produced status updates.
//  Does not own: Dashboard action-state derivation, preparation status storage,
//  browser launching, real download execution, verification, staging, SD card
//  writes, or workflow navigation.
//  Used by: HomebrewDashboardController and HomebrewDashboardActionState.
//

import Foundation

enum HomebrewPreparationAction: Equatable {
    case setUp(optionName: String?)
    case chooseGeneratedArchive
    case download
    case save

    var titleKey: String {
        switch self {
        case .setUp(let optionName):
            optionName == nil ? "chooseHomebrew.setupSelected.button" : "chooseHomebrew.setupNamed.button"
        case .chooseGeneratedArchive:
            "chooseHomebrew.chooseGeneratedArchive.button"
        case .download:
            "chooseHomebrew.download.button"
        case .save:
            "chooseHomebrew.save.button"
        }
    }

    var titleArguments: [String] {
        switch self {
        case .setUp(let optionName):
            optionName.map { [$0] } ?? []
        case .chooseGeneratedArchive, .download, .save:
            []
        }
    }

    var systemImageName: String {
        switch self {
        case .setUp:
            "safari"
        case .chooseGeneratedArchive:
            "doc.badge.plus"
        case .download:
            "arrow.down.circle"
        case .save:
            "square.and.arrow.down"
        }
    }
}

enum PreparationUpdate {
    case status(HomebrewPreparationStatus, HomebrewPreparationStateTransitionReason)
    case prepared(PreparedHomebrew, HomebrewPreparationStateTransitionReason)
}

@MainActor
protocol HomebrewPreparationExecutor {
    func perform(
        _ action: HomebrewPreparationAction, for option: HomebrewOption,
        update: @escaping @MainActor (PreparationUpdate) -> Void
    ) async
}

struct ImmediateHomebrewPreparationExecutor: HomebrewPreparationExecutor {
    private let payloadDownloader: any HomebrewPayloadDownloading
    private let archiveExtractor: any HomebrewArchiveExtracting
    private let browserOpener: any BrowserOpening
    private let generatedArchiveSelector: any GeneratedArchiveSelecting
    private let diagnosticsRecorder: (any HomebrewPreparationDiagnosticsRecording)?

    init(
        payloadDownloader: any HomebrewPayloadDownloading = URLSessionHomebrewPayloadDownloader(),
        archiveExtractor: any HomebrewArchiveExtracting = ZIPFoundationHomebrewArchiveExtractor(),
        browserOpener: any BrowserOpening = AppKitBrowserOpener(),
        generatedArchiveSelector: any GeneratedArchiveSelecting = AppKitGeneratedArchiveSelector(),
        diagnosticsRecorder: (any HomebrewPreparationDiagnosticsRecording)? = nil
    ) {
        self.payloadDownloader = payloadDownloader
        self.archiveExtractor = archiveExtractor
        self.browserOpener = browserOpener
        self.generatedArchiveSelector = generatedArchiveSelector
        self.diagnosticsRecorder = diagnosticsRecorder
    }

    func perform(
        _ action: HomebrewPreparationAction, for option: HomebrewOption,
        update: @escaping @MainActor (PreparationUpdate) -> Void
    ) async {
        guard !Task.isCancelled else { return }
        switch action {
        case .setUp:
            guard option.source == .builtIn(.wilbrand), let url = option.setupURL else {
                update(.status(.failed(message: String(localized: "chooseHomebrew.import.failed")), .generatedArchiveImportFailed))
                return
            }
            browserOpener.open(url)
            record(.browserOpened, option)
            update(.status(.generatedArchiveRequired, .browserOpened))
        case .chooseGeneratedArchive, .download:
            await prepare(option, importing: action == .chooseGeneratedArchive, update: update)
        case .save:
            update(.status(.saving(progress: 0), .saveStarted))
            update(.status(.failed(message: String(localized: "chooseHomebrew.save.notImplemented")), .saveFailed))
        }
    }

    private func prepare(
        _ option: HomebrewOption, importing: Bool,
        update: @escaping @MainActor (PreparationUpdate) -> Void
    ) async {
        var extracting = false
        do {
            let attempt = try PreparationAttempt()
            if importing {
                guard option.source == .builtIn(.wilbrand) else { throw CocoaError(.fileReadUnsupportedScheme) }
                record(.generatedArchiveSelectionRequested, option)
                guard let source = try await generatedArchiveSelector.selectGeneratedArchive(for: option) else {
                    record(.generatedArchiveSelectionCancelled, option)
                    update(.status(.generatedArchiveRequired, .generatedArchiveImportCancelled))
                    return
                }
                try Task.checkCancellation()
                update(.status(.extracting, .extractionStarted))
                try await attempt.importArchive(from: source)
                record(.generatedArchiveStored, option)
            } else {
                guard option.source == .builtIn(.hackMii), let request = option.downloadRequest else {
                    throw HomebrewDownloadError.insecureSourceURL
                }
                record(.downloadRequested, option)
                update(.status(.downloading(progress: 0), .downloadStarted))
                try await payloadDownloader.download(request, into: attempt) { progress in
                    update(.status(.downloading(progress: progress), .downloadProgressed))
                }
                try Task.checkCancellation()
                update(.status(.extracting, .extractionStarted))
            }
            extracting = true
            record(.extractionStarted, option)
            let result = try await archiveExtractor.extractArchive(in: attempt, for: option)
            try Task.checkCancellation()
            record(.extractionCompleted, option)
            if !importing { record(.downloadCompleted, option) }
            update(.prepared(result, importing ? .generatedArchiveImported : .downloadCompleted))
        } catch {
            guard !Task.isCancelled else { return }
            if extracting {
                record(.extractionFailed, option)
                update(.status(.failed(message: String(localized: "chooseHomebrew.extraction.failed")), .extractionFailed))
            } else if importing {
                record(.generatedArchiveValidationFailed, option)
                update(.status(.failed(message: String(localized: "chooseHomebrew.import.failed")), .generatedArchiveImportFailed))
            } else {
                record(.downloadFailed, option)
                update(.status(.failed(message: String(localized: "chooseHomebrew.download.failed")), .downloadFailed))
            }
        }
    }

    private func record(_ action: HomebrewPreparationDiagnosticAction, _ option: HomebrewOption) {
        guard !Task.isCancelled else { return }
        diagnosticsRecorder?.record(action: action, option: option)
    }
}
