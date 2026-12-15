//
//  HomebrewDashboardActionState.swift
//  Homebrew Assistant
//
//  Purpose: Models the Choose Homebrew dashboard's current action phase.
//  Owns: Dashboard action-state identity, mapping from action state to
//  preparation action intent, and bottom-bar configuration for dashboard actions.
//  Does not own: Dashboard selection state, preparation status storage, option
//  rendering, preparation execution, download execution, save/export execution,
//  workflow navigation, or bottom-bar rendering.
//  Used by: HomebrewDashboardController.
//

import Foundation

enum HomebrewDashboardActionState: Equatable {
    case nothingSelected
    case needsSetup(optionName: String?)
    case readyToDownload
    case downloading
    case extracting
    case needsGeneratedArchiveFile
    case readyToSave
    case saving
    case failed
    case complete

    var preparationAction: HomebrewPreparationAction? {
        switch self {
        case .needsSetup(let optionName):
            .setUp(optionName: optionName)
        case .readyToDownload:
            .download
        case .needsGeneratedArchiveFile:
            .chooseGeneratedArchive
        case .readyToSave, .nothingSelected, .downloading, .extracting, .saving, .failed, .complete:
            nil
        }
    }

    func bottomBarConfiguration(controller: HomebrewDashboardController) -> WorkflowBottomBarConfiguration {
        guard !isBusy else {
            return WorkflowBottomBarConfiguration(canGoForwardOverride: false)
        }

        let contextualActions = contextualActions(controller: controller)

        return WorkflowBottomBarConfiguration(
            contextualActions: contextualActions,
            canGoForwardOverride: contextualActions.isEmpty ? nil : false
        )
    }

    private func contextualActions(controller: HomebrewDashboardController) -> [WorkflowStepAction] {
        if self == .readyToSave {
            return [WorkflowStepAction(
                titleKey: "chooseHomebrew.review.button",
                systemImageName: "doc.text.magnifyingglass"
            ) { [weak controller] in
                guard controller?.actionState == .readyToSave else { return }
                controller?.onReview?()
            }]
        }
        guard let preparationAction else { return [] }

        return [
            WorkflowStepAction(
                titleKey: preparationAction.titleKey,
                titleArguments: preparationAction.titleArguments,
                systemImageName: preparationAction.systemImageName
            ) { [weak controller] in
                Task {
                    await controller?.perform(preparationAction)
                }
            }
        ]
    }

    private var isBusy: Bool {
        switch self {
        case .downloading, .extracting, .saving:
            true
        case .nothingSelected, .needsSetup, .readyToDownload, .needsGeneratedArchiveFile, .readyToSave, .failed, .complete:
            false
        }
    }
}
