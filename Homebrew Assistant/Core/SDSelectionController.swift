//
//  SDSelectionController.swift
//  Homebrew Assistant
//
//  Purpose: Coordinates SD card selection state and SD card selection bottom-bar
//  action policy for the active workflow session.
//  Owns: SD card picker presentation state, selected-volume scoped access,
//  selected drive display state, selected-volume readiness, selection error
//  state, SD card selection reset, SD card
//  selection action state, deterministic action-state derivation, and SD card
//  selection bottom-bar configuration.
//  Does not own: SD card selection UI layout, bottom-bar rendering, native
//  volume metadata lookup policy, file writes, staging, recipe preparation, or
//  workflow navigation.
//  Uses: ScopedAccessManager for scoped filesystem access, SDCardValidationService
//  for SD card readiness classification, and DiskUtilityOpening for Disk Utility
//  launch requests.
//

import Combine
import Foundation

@MainActor
final class SDSelectionController: ObservableObject, Identifiable {
    @Published var isVolumeImporterPresented = false
    @Published private(set) var readiness: SDCardReadiness?
    @Published private(set) var selectedDrive: SelectedDrive?
    @Published private(set) var selectionErrorMessage: String?
    @Published private(set) var actionState: SDSelectionActionState

    let scopedAccessManager: ScopedAccessManager

    private let sdCardValidationService: SDCardValidationService
    private let diskUtilityOpener: any DiskUtilityOpening

    init() {
        self.scopedAccessManager = ScopedAccessManager()
        self.sdCardValidationService = SDCardValidationService()
        self.diskUtilityOpener = AppKitDiskUtilityOpener()
        self.actionState = .needsSelection
    }

    convenience init(
        scopedAccessManager: ScopedAccessManager,
        sdCardValidationService: SDCardValidationService
    ) {
        self.init(
            scopedAccessManager: scopedAccessManager,
            sdCardValidationService: sdCardValidationService,
            diskUtilityOpener: AppKitDiskUtilityOpener()
        )
    }

    init(
        scopedAccessManager: ScopedAccessManager,
        sdCardValidationService: SDCardValidationService,
        diskUtilityOpener: any DiskUtilityOpening
    ) {
        self.scopedAccessManager = scopedAccessManager
        self.sdCardValidationService = sdCardValidationService
        self.diskUtilityOpener = diskUtilityOpener
        self.actionState = .needsSelection
    }

    #if DEBUG
    private(set) var simulatedCard: SimulatedSDCard?

    func selectSimulatedCard() {
        clearSelection()
        do {
            simulatedCard = try SimulatedSDCard()
            refreshSimulation()
        } catch {
            selectionErrorMessage = String(localized: "sdSelection.simulated.error")
        }
    }

    private func refreshSimulation() {
        guard let metadata = simulatedCard?.metadata else {
            clearSelection()
            selectionErrorMessage = String(localized: "sdSelection.simulated.error")
            return
        }
        readiness = .ready(metadata)
        selectedDrive = SelectedDrive(volumeURL: metadata.volumeURL, readiness: .ready(metadata))
        synchronizeActionState()
    }
    #endif

    var selectedVolumeURL: URL? {
        #if DEBUG
        if let simulatedCard { return simulatedCard.url }
        #endif
        return scopedAccessManager.selectedVolumeURL
    }

    var bottomBarConfiguration: WorkflowBottomBarConfiguration {
        actionState.bottomBarConfiguration(controller: self)
    }

    func bottomBarConfiguration(for actionState: SDSelectionActionState) -> WorkflowBottomBarConfiguration {
        actionState.bottomBarConfiguration(controller: self)
    }

    private func actionState(for readiness: SDCardReadiness?) -> SDSelectionActionState {
        if readiness?.isReady == true {
            return .ready
        }

        if case .unavailable(reason: .unsupportedFileSystem, metadata: _) = readiness {
            return .unsupportedFilesystem
        }

        return .needsSelection
    }

    func openDiskUtility() {
        diskUtilityOpener.openDiskUtility()
    }

    func presentVolumeImporter() {
        isVolumeImporterPresented = true
    }

    func handleVolumeSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let selectedURL = urls.first else {
                clearSelection()
                selectionErrorMessage = String(localized: "sdSelection.error.noVolumeSelected")
                return
            }

            validateSelectedVolume(selectedURL)
        case .failure:
            clearSelection()
            selectionErrorMessage = String(localized: "sdSelection.error.selectionFailed")
        }
    }

    func activeExportVolume() throws -> DiskVolumeMetadata {
        #if DEBUG
        if let simulatedCard {
            guard let metadata = simulatedCard.metadata else { throw SDExportError.unavailable }
            return metadata
        }
        #endif
        guard scopedAccessManager.isAccessingSelectedVolume,
              let url = scopedAccessManager.selectedVolumeURL,
              case .ready(let metadata) = sdCardValidationService.readiness(for: url)
        else { throw SDExportError.unavailable }
        return metadata
    }

    func revalidateSelectedVolume() {
        #if DEBUG
        if simulatedCard != nil { refreshSimulation(); return }
        #endif
        guard let selectedVolumeURL = selectedDrive?.volumeURL else {
            return
        }

        validateSelectedVolume(selectedVolumeURL)
    }

    func clearSelection() {
        #if DEBUG
        simulatedCard = nil
        #endif
        scopedAccessManager.reset()
        readiness = nil
        selectedDrive = nil
        selectionErrorMessage = nil
        synchronizeActionState()
    }

    func reset() {
        clearSelection()
        isVolumeImporterPresented = false
    }

    private func validateSelectedVolume(_ selectedURL: URL) {
        #if DEBUG
        simulatedCard = nil
        #endif
        guard scopedAccessManager.startAccessing(selectedURL) else {
            clearSelection()
            selectionErrorMessage = String(localized: "sdSelection.error.scopedAccessFailed")
            return
        }

        let resolvedReadiness = sdCardValidationService.readiness(for: selectedURL)
        readiness = resolvedReadiness
        selectedDrive = SelectedDrive(volumeURL: selectedURL, readiness: resolvedReadiness)
        synchronizeActionState()

        switch resolvedReadiness {
        case .ready:
            selectionErrorMessage = nil
        case .unavailable:
            selectionErrorMessage = nil
            scopedAccessManager.stopAccessingSelectedVolume()
        }
    }

    private func synchronizeActionState() {
        let actionState = actionState(for: readiness)
        if self.actionState != actionState {
            self.actionState = actionState
        }
    }
}
