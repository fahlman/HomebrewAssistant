// One dashboard session owns the active card, preparation and verified export.
// A replacement picker has its own scope until the candidate is validated.
import Combine
import Foundation

@MainActor
final class WorkflowSessionController: ObservableObject {
    private(set) var sdSelectionController: SDSelectionController
    let homebrewDashboardController: HomebrewDashboardController
    @Published private(set) var cardPicker: SDSelectionController?
    @Published private(set) var volume: DiskVolumeMetadata?
    @Published private(set) var actions: [WorkflowStepAction] = []
    private var readinessObservation: AnyCancellable?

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

    init(
        sdSelectionController: SDSelectionController = SDSelectionController(),
        homebrewDashboardController: HomebrewDashboardController? = nil
    ) {
        self.sdSelectionController = sdSelectionController
        self.homebrewDashboardController = homebrewDashboardController ?? HomebrewDashboardController()
        self.homebrewDashboardController.preparationDidChange = { [weak self] in
            self?.refreshPreparedFiles()
            self?.refreshActions()
        }
        observeCard()
    }

    func presentCardPicker() {
        guard !exportState.isWorking, cardPicker == nil else { return }
        cardPicker = SDSelectionController()
    }

    func cancelCardPicker() {
        cardPicker?.reset()
        cardPicker = nil
    }

    func acceptCard(_ candidate: SDSelectionController) {
        guard candidate === cardPicker, candidate.readiness?.isReady == true,
              !exportState.isWorking else { return }
        let old = sdSelectionController
        readinessObservation = nil
        sdSelectionController = candidate
        cardPicker = nil
        observeCard()
        old.reset()
    }

    func endSession() {
        cancelCardPicker()
        fileReview = nil
        homebrewDashboardController.endSession()
        sdSelectionController.reset()
    }

    private func observeCard() {
        readinessObservation = sdSelectionController.$readiness.sink { [weak self] readiness in
            guard let self else { return }
            let current: DiskVolumeMetadata?
            if case .ready(let metadata) = readiness { current = metadata } else { current = nil }
            if let previous = self.volume,
               previous.volumeURL != current?.volumeURL ||
               previous.volumeUUID?.isEmpty != false || previous.volumeUUID != current?.volumeUUID {
                self.fileReview = nil
                self.homebrewDashboardController.endSession()
            }
            self.volume = current
            self.refreshPreparedFiles()
            self.refreshActions()
        }
    }

    @discardableResult
    func writeAndVerify(reviewID: UUID) -> Task<Void, Never>? {
        guard let review = fileReview, review.id == reviewID, exportTask == nil,
              cardPicker == nil, volume != nil,
              let source = homebrewDashboardController.exportSource(for: review) else { return nil }

        exportState = .working(.init(phase: .checking, path: "", index: 0, count: review.fileCount))
        refreshActions()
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
                self.refreshActions()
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

    private func refreshPreparedFiles() {
        let dashboard = homebrewDashboardController
        if dashboard.actionState == .complete && exportState == .verified { return }
        guard let groups = dashboard.preparedGroups, let volume else {
            if fileReview != nil { fileReview = nil }
            return
        }
        if fileReview?.groups == groups && fileReview?.volume == volume { return }
        fileReview = PreparedFileReview(volume: volume, groups: groups)
    }

    private func refreshActions() {
        guard volume != nil else { actions = []; return }
        let action: WorkflowStepAction
        if exportState.isWorking {
            action = WorkflowStepAction(titleKey: "export.cancel", systemImageName: "stop.circle") { [weak self] in
                self?.cancelExport()
            }
        } else if exportState == .verified {
            action = WorkflowStepAction(titleKey: "workflow.finished.restart", systemImageName: "arrow.counterclockwise") { [weak self] in
                guard let self, self.exportState == .verified else { return }
                self.endSession()
                self.presentCardPicker()
            }
        } else if let review = fileReview, review.isExportable {
            let id = review.id
            action = WorkflowStepAction(titleKey: "export.write", systemImageName: "sdcard") { [weak self] in
                self?.writeAndVerify(reviewID: id)
            }
        } else {
            actions = homebrewDashboardController.bottomBarConfiguration.contextualActions
            return
        }
        actions = [action]
    }
}
