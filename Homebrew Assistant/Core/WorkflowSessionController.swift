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

    @Published private(set) var fileReview: PreparedFileReview? {
        didSet {
            if oldValue?.id != fileReview?.id {
                exportTask?.cancel()
                exportTask = nil
                exportState = .idle
            }
        }
    }
    @Published private(set) var exportState: SDExportState = .idle
    private var exportTask: Task<Void, Never>?

    private var updatingReadiness = false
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

    @discardableResult
    func writeAndVerify(reviewID: UUID) -> Task<Void, Never>? {
        guard let review = fileReview, review.id == reviewID, exportTask == nil,
              coordinator.selectedItem == .fixed(.chooseItems),
              let source = homebrewDashboardController.exportSource(for: review) else { return nil }

        exportState = .working(.init(phase: .checking, path: "", index: 0, count: review.fileCount))
        synchronizeBottomBarState()
        homebrewDashboardController.recordExport(.exportStarted)
        let task = Task { [weak self] in
            let failure: SDExportError?
            do {
                try await SDExportService().export(review: review, prepared: source) { [weak self] in
                    guard let self, self.fileReview?.id == reviewID else { throw CancellationError() }
                    return try self.sdSelectionController.activeExportVolume()
                } report: { [weak self] progress in
                    guard self?.fileReview?.id == reviewID else { return }
                    self?.exportState = .working(progress)
                }
                try Task.checkCancellation()
                failure = nil
            } catch {
                failure = Task.isCancelled || error is CancellationError ? .cancelled : (error as? SDExportError ?? .io)
            }
            guard let self, self.fileReview?.id == reviewID else { return }
            self.exportTask = nil
            if let failure {
                let path: String?
                if case .working(let progress) = self.exportState,
                   [.invalid, .conflict, .verification, .io].contains(failure), !progress.path.isEmpty {
                    path = progress.path
                } else {
                    path = nil
                }
                self.exportState = .failed(failure, path: path)
                self.homebrewDashboardController.recordExport(failure == .cancelled ? .exportCancelled : .exportFailed)
                self.synchronizeBottomBarState()
            } else {
                self.exportState = .verified
                self.homebrewDashboardController.finishExport(review)
            }
        }
        exportTask = task
        return task
    }

    func cancelExport() {
        exportTask?.cancel()
    }

    func goBack() {
        guard !exportState.isWorking else { return }
        coordinator.goBack()
    }

    func goForward() {
        coordinator.goForward()
    }

    private func handleSelectedStepChange(to selectedItem: WorkflowItem?) {
        if selectedItem == .fixed(.sdCardSelection), !updatingReadiness {
            sdSelectionController.revalidateSelectedVolume()
        } else if selectedItem == .fixed(.chooseItems) {
            refreshPreparedFiles()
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
        // Read selection and prepared files together after the state mutation.
        // @Published otherwise supplies the new phase before the stored value changes.
        homebrewDashboardController.preparationDidChange = { [weak self] in
            guard let self else { return }
            self.refreshPreparedFiles()
            self.updateChooseHomebrewState(for: self.homebrewDashboardController.actionState)
            self.synchronizeBottomBarState()
        }
    }

    private func refreshPreparedFiles() {
        let dashboard = homebrewDashboardController
        if dashboard.actionState == .complete && exportState == .verified { return }
        guard coordinator.selectedItem == .fixed(.chooseItems),
              let groups = dashboard.preparedGroups,
              let volume = previousVolume else {
            if fileReview != nil { fileReview = nil }
            return
        }
        if fileReview?.groups == groups && fileReview?.volume == volume { return }
        fileReview = PreparedFileReview(volume: volume, groups: groups)
    }

    private func bindSDSelectionReadinessToWorkflowState() {
        sdSelectionController.$readiness
            .dropFirst()
            .sink { [weak self] readiness in
                self?.updateSDCardSelectionState(for: readiness)
                self?.refreshPreparedFiles()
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

    private func synchronizeBottomBarState(sdActionState: SDSelectionActionState? = nil) {
        let configuration: WorkflowBottomBarConfiguration
        switch coordinator.selectedItem {
        case .fixed(.sdCardSelection):
            configuration = sdSelectionController.bottomBarConfiguration(for: sdActionState ?? sdSelectionController.actionState)
        case .fixed(.chooseItems):
            configuration = dashboardConfiguration()
        case nil:
            configuration = .automatic
        }
        bottomBarState = WorkflowBottomBarState(
            canGoBack: coordinator.canGoBack,
            canGoForward: coordinator.canGoForward,
            showsNext: coordinator.selectedItem == .fixed(.sdCardSelection),
            isWriting: exportState.isWorking,
            configuration: configuration
        )
    }

    private func dashboardConfiguration() -> WorkflowBottomBarConfiguration {
        let action: WorkflowStepAction
        if exportState.isWorking {
            action = WorkflowStepAction(titleKey: "export.cancel", systemImageName: "stop.circle") { [weak self] in
                self?.cancelExport()
            }
        } else if exportState == .verified {
            action = WorkflowStepAction(titleKey: "workflow.finished.restart", systemImageName: "arrow.counterclockwise") { [weak self] in
                guard let self, self.exportState == .verified else { return }
                self.homebrewDashboardController.endSession()
                self.sdSelectionController.reset()
                self.coordinator.resetWorkflow()
            }
        } else if let review = fileReview, review.isExportable {
            let id = review.id
            action = WorkflowStepAction(titleKey: "export.write", systemImageName: "sdcard") { [weak self] in
                self?.writeAndVerify(reviewID: id)
            }
        } else {
            return homebrewDashboardController.bottomBarConfiguration
        }
        return WorkflowBottomBarConfiguration(contextualActions: [action], canGoForwardOverride: false)
    }

    private func updateSDCardSelectionState(for readiness: SDCardReadiness?) {
        // A failed check can navigate back to selection during the readiness
        // notification. Do not start a second check from that navigation.
        updatingReadiness = true
        defer { updatingReadiness = false }
        let current: DiskVolumeMetadata?
        if case .ready(let metadata) = readiness { current = metadata } else { current = nil }
        if let previousVolume,
           previousVolume.volumeURL != current?.volumeURL ||
           previousVolume.volumeUUID == nil || previousVolume.volumeUUID != current?.volumeUUID {
            fileReview = nil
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
