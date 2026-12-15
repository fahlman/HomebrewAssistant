//
//  WorkflowSessionController.swift
//  Homebrew Assistant
//
//  Purpose: Coordinates the active workflow session and cross-controller state
//  synchronization.
//  Owns: WorkflowCoordinator, SDSelectionController, HomebrewDashboardController,
//  selected-step bottom-bar state snapshots, navigation intent forwarding,
//  synchronization from SD card readiness into fixed workflow-step state, and
//  synchronization from dashboard action state into fixed workflow-step state.
//  Does not own: App launch, SwiftUI layout, sidebar rendering, detail-view
//  routing, bottom button rendering, SD card validation policy, scoped filesystem
//  access implementation, recipe loading, downloads, staging, or file writes.
//  Uses: WorkflowCoordinator, SDSelectionController, and
//  HomebrewDashboardController for session state.
//

import Combine
import Foundation

@MainActor
final class WorkflowSessionController: ObservableObject {
    let coordinator: WorkflowCoordinator
    let sdSelectionController: SDSelectionController
    let homebrewDashboardController: HomebrewDashboardController

    @Published private(set) var bottomBarState: WorkflowBottomBarState

    private var previousVolume: DiskVolumeMetadata?
    private var cancellables: Set<AnyCancellable> = []

    init(
        coordinator: WorkflowCoordinator = WorkflowCoordinator(),
        sdSelectionController: SDSelectionController = SDSelectionController(),
        homebrewDashboardController: HomebrewDashboardController? = nil
    ) {
        self.coordinator = coordinator
        self.sdSelectionController = sdSelectionController
        self.homebrewDashboardController = homebrewDashboardController ?? HomebrewDashboardController()
        self.bottomBarState = .initial
        bindSelectedStepDisplayChanges()
        bindHomebrewDashboardActionBottomBarChanges()
        bindSDSelectionReadinessToWorkflowState()
        bindSDSelectionActionBottomBarChanges()
        synchronizeWorkflowStepStates()
        synchronizeBottomBarState()
    }

    func goBack() {
        coordinator.goBack()
    }

    func goForward() {
        coordinator.goForward()
    }

    private func handleSelectedStepChange(to selectedItem: WorkflowItem?) {
        if selectedItem == .fixed(.sdCardSelection) {
            sdSelectionController.revalidateSelectedVolume()
        }

        synchronizeBottomBarState()
    }

    private func synchronizeWorkflowStepStates() {
        updateSDCardSelectionState(for: sdSelectionController.readiness)
        updateChooseHomebrewState(for: homebrewDashboardController.actionState)
    }

    private func bindSelectedStepDisplayChanges() {
        coordinator.selectedItemDidChange = { [weak self] selectedItem in
            self?.handleSelectedStepChange(to: selectedItem)
        }
    }

    private func bindHomebrewDashboardActionBottomBarChanges() {
        homebrewDashboardController.$actionState
            .dropFirst()
            .sink { [weak self] actionState in
                self?.updateChooseHomebrewState(for: actionState)
                self?.synchronizeBottomBarState(dashboardActionState: actionState)
            }
            .store(in: &cancellables)
    }

    private func bindSDSelectionReadinessToWorkflowState() {
        sdSelectionController.$readiness
            .dropFirst()
            .sink { [weak self] readiness in
                self?.updateSDCardSelectionState(for: readiness)
                self?.synchronizeBottomBarState()
            }
            .store(in: &cancellables)
    }

    private func bindSDSelectionActionBottomBarChanges() {
        sdSelectionController.$actionState
            .dropFirst()
            .sink { [weak self] actionState in
                self?.synchronizeBottomBarState(sdActionState: actionState)
            }
            .store(in: &cancellables)
    }

    private func synchronizeBottomBarState(
        sdActionState: SDSelectionActionState? = nil,
        dashboardActionState: HomebrewDashboardActionState? = nil
    ) {
        bottomBarState = WorkflowBottomBarState(
            canGoBack: coordinator.canGoBack,
            canGoForward: coordinator.canGoForward,
            configuration: selectedStepBottomBarConfiguration(
                sdActionState: sdActionState,
                dashboardActionState: dashboardActionState
            )
        )
    }

    private func selectedStepBottomBarConfiguration(
        sdActionState: SDSelectionActionState? = nil,
        dashboardActionState: HomebrewDashboardActionState? = nil
    ) -> WorkflowBottomBarConfiguration {
        switch coordinator.selectedItem {
        case .fixed(.sdCardSelection):
            if let sdActionState {
                return sdSelectionController.bottomBarConfiguration(for: sdActionState)
            }

            return sdSelectionController.bottomBarConfiguration
        case .fixed(.chooseItems):
            if let dashboardActionState {
                return homebrewDashboardController.bottomBarConfiguration(for: dashboardActionState)
            }

            return homebrewDashboardController.bottomBarConfiguration
        case nil:
            return .automatic
        }
    }

    private func updateSDCardSelectionState(for readiness: SDCardReadiness?) {
        let current: DiskVolumeMetadata?
        if case .ready(let metadata) = readiness { current = metadata } else { current = nil }
        if let previousVolume,
           previousVolume.volumeURL != current?.volumeURL ||
           previousVolume.volumeUUID == nil || previousVolume.volumeUUID != current?.volumeUUID {
            homebrewDashboardController.endSession()
            coordinator.invalidateWorkflow(after: .fixed(.sdCardSelection))
        }
        previousVolume = current
        let stepState = stepState(for: readiness)
        let isCompleted = readiness?.isReady == true
        if coordinator.isCompleted(.fixed(.sdCardSelection)) != isCompleted {
            coordinator.invalidateWorkflow(after: .fixed(.sdCardSelection))
            coordinator.setWorkflowItem(
                .fixed(.sdCardSelection),
                isCompleted: isCompleted
            )
        }
        coordinator.mark(.fixed(.sdCardSelection), as: stepState)
    }

    private func updateChooseHomebrewState(for actionState: HomebrewDashboardActionState) {
        let stepState = stepState(for: actionState)
        let isCompleted = stepState.status == .completed
        if coordinator.isCompleted(.fixed(.chooseItems)) != isCompleted {
            coordinator.setWorkflowItem(
                .fixed(.chooseItems),
                isCompleted: isCompleted
            )
        }
        coordinator.mark(.fixed(.chooseItems), as: stepState)
    }

    private func stepState(for readiness: SDCardReadiness?) -> StepState {
        switch readiness {
        case .ready:
            StepState(status: .completed)
        case .unavailable:
            StepState(status: .failed)
        case nil:
            StepState(status: .notStarted)
        }
    }

    private func stepState(for actionState: HomebrewDashboardActionState) -> StepState {
        return switch actionState {
        case .nothingSelected:
            StepState(status: .notStarted)
        case .needsSetup, .readyToDownload, .downloading, .extracting, .needsGeneratedArchiveFile, .readyToSave, .saving:
            StepState(status: .inProgress)
        case .failed:
            StepState(status: .failed)
        case .complete:
            StepState(status: .completed)
        }
    }
}
