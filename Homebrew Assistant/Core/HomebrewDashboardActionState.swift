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
        guard let preparationAction else { return WorkflowBottomBarConfiguration(contextualActions: []) }

        return WorkflowBottomBarConfiguration(contextualActions: [
            WorkflowStepAction(
                titleKey: preparationAction.titleKey,
                titleArguments: preparationAction.titleArguments,
                systemImageName: preparationAction.systemImageName
            ) { [weak controller] in
                Task {
                    await controller?.perform(preparationAction)
                }
            }
        ])
    }
}
