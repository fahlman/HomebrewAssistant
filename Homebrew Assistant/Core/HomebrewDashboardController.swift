//
//  HomebrewDashboardController.swift
//  Homebrew Assistant
//
//  Purpose: Coordinates the Choose Homebrew dashboard's options, selection,
//  preparation state, and bottom-bar action policy.
//  Owns: Dashboard filter state, sort state, visible option ordering,
//  selection updates, selected option derivation, preparation status storage/mapping,
//  failure explanations for selections the filter hides,
//  preparation transition recording, explicit dashboard action state, explicit
//  completion state, and Choose Homebrew bottom-bar configuration.
//  Does not own: Homebrew option rendering, bottom-bar rendering, recipe
//  loading, download execution, verification, archive extraction, staging,
//  SD card writes, or workflow navigation.
//  Uses: HomebrewOption IDs for dashboard-owned selection state,
//  BuiltInHomebrewCatalog for built-in homebrew option metadata,
//  HomebrewPreparationStateStore for per-option preparation state, and
//  HomebrewPreparationExecutor for setup/download/save execution intents.
//

import Combine
import Foundation

@MainActor
final class HomebrewDashboardController: ObservableObject {
    @Published var selectedCategoryFilter: HomebrewCategoryFilter = .all
    @Published var selectedSortMode: HomebrewSortMode = .category
    @Published private(set) var selectedOptionIDs: Set<HomebrewOption.ID>
    @Published private var preparationStateStore: HomebrewPreparationStateStore
    @Published private(set) var actionState: HomebrewDashboardActionState
    @Published private(set) var preparationTransitions: [HomebrewPreparationStateTransition]

    var preparationDidChange: (() -> Void)?

    func archiveContents(for option: HomebrewOption) -> [PreparedFile]? {
        guard isSelected(option), let files = preparationStateStore.files(for: option.id),
              !files.isEmpty else { return nil }
        return files
    }

    var preparedGroups: [PreparedFileReview.Group]? {
        guard actionState == .readyToSave else { return nil }
        var groups: [PreparedFileReview.Group] = []
        for option in selectedOptions where status(for: option) != .saved {
            guard let result = preparationStateStore.prepared(for: option.id), !result.files.isEmpty else {
                return nil
            }
            groups.append(.init(id: option.id, name: option.name, files: result.files))
        }
        return groups.isEmpty ? nil : groups
    }

    private let builtInHomebrewCatalog: BuiltInHomebrewCatalog
    private let diagnosticsStore: HomebrewPreparationDiagnosticsStore
    private let preparationExecutor: any HomebrewPreparationExecutor
    private var active: [HomebrewOption.ID: (id: UUID, task: Task<Void, Never>)] = [:]

    init(
        builtInHomebrewCatalog: BuiltInHomebrewCatalog? = nil,
        preparationStateStore: HomebrewPreparationStateStore? = nil,
        selectedOptionIDs: Set<HomebrewOption.ID>? = nil,
        diagnosticsStore: HomebrewPreparationDiagnosticsStore? = nil,
        preparationExecutor: (any HomebrewPreparationExecutor)? = nil
    ) {
        let diagnosticsStore = diagnosticsStore ?? HomebrewPreparationDiagnosticsStore()
        let builtInHomebrewCatalog = builtInHomebrewCatalog ?? BuiltInHomebrewCatalog()

        self.builtInHomebrewCatalog = builtInHomebrewCatalog
        self.preparationStateStore = preparationStateStore
            ?? HomebrewPreparationStateStore()
        self.selectedOptionIDs = selectedOptionIDs
            ?? []
        self.diagnosticsStore = diagnosticsStore
        self.preparationExecutor = preparationExecutor ?? ImmediateHomebrewPreparationExecutor(
            diagnosticsRecorder: diagnosticsStore
        )
        self.actionState = .nothingSelected
        self.preparationTransitions = []
        synchronizeActionState()
    }

    var visibleOptions: [HomebrewOption] {
        availableOptions
            .filter { selectedCategoryFilter.includes($0.category) }
            .sorted(using: selectedSortMode)
    }

    /// Why selected homebrew failed, for cards the current filter hides. Actions
    /// include hidden selections, so their failures still need an explanation.
    /// Derived, so it can't go stale. A message a visible card already shows is
    /// left out.
    var hiddenFailureMessages: [String] {
        var shownMessages = Set(visibleOptions.compactMap { status(for: $0).failureMessage })

        return selectedOptions.compactMap { option in
            guard let message = status(for: option).failureMessage,
                  shownMessages.insert(message).inserted else {
                return nil
            }

            return message
        }
    }

    func status(for option: HomebrewOption) -> HomebrewPreparationStatus {
        guard isSelected(option) else {
            return .notSelected
        }

        let storedStatus = preparationStateStore[option.id]
        guard storedStatus == .notSelected else {
            return storedStatus
        }

        return initialPreparationStatus(for: option)
    }

    func preparedPayloadURL(for option: HomebrewOption) -> URL? {
        preparationStateStore.prepared(for: option.id)?.attempt.archive
    }

    func extractedPayloadDirectoryURL(for option: HomebrewOption) -> URL? {
        preparationStateStore.prepared(for: option.id)?.attempt.output
    }

    private var derivedActionState: HomebrewDashboardActionState {
        let selectedPreparationStates = selectedPreparationStates

        guard !selectedPreparationStates.isEmpty else {
            return .nothingSelected
        }

        if selectedPreparationStates.containsDownloading {
            return .downloading
        }

        if selectedPreparationStates.contains(.extracting) {
            return .extracting
        }

        if selectedPreparationStates.containsSaving {
            return .saving
        }

        let setupRequiredOptions = selectedPreparationStates.options(matching: .setupRequired)
        if setupRequiredOptions.count == 1 {
            return .needsSetup(optionName: setupRequiredOptions[0].name)
        }
        if setupRequiredOptions.count > 1 {
            return .needsSetup(optionName: nil)
        }

        if selectedPreparationStates.contains(.generatedArchiveRequired) {
            return .needsGeneratedArchiveFile
        }

        if selectedPreparationStates.contains(.readyToDownload) {
            return .readyToDownload
        }

        // Review applies to the whole selection, including filtered-out cards.
        if selectedPreparationStates.containsFailure {
            return .failed
        }

        if selectedPreparationStates.contains(.readyToSave) {
            return .readyToSave
        }

        return .complete
    }

    var bottomBarConfiguration: WorkflowBottomBarConfiguration {
        actionState.bottomBarConfiguration(controller: self)
    }

    func exportSource(for review: PreparedFileReview) -> PreparedHomebrew? {
        guard review.isExportable, let group = review.groups.first,
              actionState == .readyToSave, selectedOptionIDs == [group.id],
              let source = preparationStateStore.prepared(for: group.id),
              source.files == group.files else { return nil }
        return source
    }

    func recordExport(_ event: HomebrewPreparationDiagnosticAction) {
        diagnosticsStore.record(action: event, option: selectedOptions.first)
    }

    func finishExport(_ review: PreparedFileReview) {
        guard exportSource(for: review) != nil, let option = selectedOptions.first else { return }
        recordExport(.exportVerified)
        apply(.status(.saved, .saveCompleted), to: option)
    }

    var preparationDiagnostics: [HomebrewPreparationDiagnosticEvent] {
        diagnosticsStore.events
    }

    func bottomBarConfiguration(for actionState: HomebrewDashboardActionState) -> WorkflowBottomBarConfiguration {
        actionState.bottomBarConfiguration(controller: self)
    }

    func perform(_ action: HomebrewPreparationAction) async {
        guard action == actionState.preparationAction else { return }
        let options = selectedOptions.filter { option in
            switch (action, status(for: option)) {
            case (.setUp, .setupRequired), (.chooseGeneratedArchive, .generatedArchiveRequired),
                 (.download, .readyToDownload): true
            default: false
            }
        }
        var tasks: [Task<Void, Never>] = []
        for option in options where active[option.id] == nil {
            let id = UUID()
            let task = Task { [weak self, preparationExecutor] in
                await preparationExecutor.perform(action, for: option) { [weak self] update in
                    guard let self, self.active[option.id]?.id == id, !Task.isCancelled else { return }
                    self.apply(update, to: option)
                }
                guard let self, self.active[option.id]?.id == id else { return }
                self.active[option.id] = nil
                if Task.isCancelled {
                    self.preparationStateStore[option.id] = self.initialPreparationStatus(for: option)
                }
                self.synchronizeActionState()
            }
            active[option.id] = (id, task)
            tasks.append(task)
        }
        for task in tasks {
            await withTaskCancellationHandler {
                await task.value
            } onCancel: {
                task.cancel()
            }
        }
    }

    func endSession() {
        for operation in active.values { operation.task.cancel() }
        active.removeAll()
        preparationStateStore.reset()
        selectedOptionIDs.removeAll()
        preparationTransitions.removeAll()
        diagnosticsStore.reset()
        synchronizeActionState()
    }

    private func apply(_ update: PreparationUpdate, to option: HomebrewOption) {
        let previous = status(for: option)
        let reason: HomebrewPreparationStateTransitionReason
        switch update {
        case .prepared(let result, let transition):
            preparationStateStore.publish(result, for: option.id)
            reason = transition
        case .status(let status, let transition):
            preparationStateStore[option.id] = status
            reason = transition
        }
        recordPreparationTransition(for: option, from: previous, to: status(for: option), reason: reason)
        synchronizeActionState()
    }

    private var selectedOptions: [HomebrewOption] {
        availableOptions.filter(isSelected)
    }

    private var selectedPreparationStates: [SelectedHomebrewPreparationState] {
        selectedOptions.map { option in
            SelectedHomebrewPreparationState(
                option: option,
                status: status(for: option)
            )
        }
    }

    private var availableOptions: [HomebrewOption] {
        builtInHomebrewCatalog.homebrewOptions
    }

    func isSelected(_ option: HomebrewOption) -> Bool {
        selectedOptionIDs.contains(option.id)
    }

    func setOption(_ option: HomebrewOption, isSelected: Bool) {
        if isSelected {
            guard !selectedOptionIDs.contains(option.id) else { return }

            selectedOptionIDs.insert(option.id)

            let storedStatus = preparationStateStore[option.id]
            let selectedStatus = storedStatus == .notSelected
                ? initialPreparationStatus(for: option)
                : storedStatus

            if storedStatus == .notSelected {
                preparationStateStore[option.id] = selectedStatus
            }

            recordPreparationTransition(
                for: option,
                from: .notSelected,
                to: selectedStatus,
                reason: .selected
            )
        } else {
            guard selectedOptionIDs.contains(option.id) else { return }

            clearPreparationStatus(for: option, reason: .deselected)
            selectedOptionIDs.remove(option.id)
            active.removeValue(forKey: option.id)?.task.cancel()
            diagnosticsStore.discardEvents(for: option.id)
        }

        synchronizeActionState()
    }

    private func clearPreparationStatus(
        for option: HomebrewOption,
        reason: HomebrewPreparationStateTransitionReason
    ) {
        let previousStatus = status(for: option)

        preparationStateStore.removeStatus(for: option.id)
        recordPreparationTransition(
            for: option,
            from: previousStatus,
            to: .notSelected,
            reason: reason
        )
    }

    private func recordPreparationTransition(
        for option: HomebrewOption,
        from previousStatus: HomebrewPreparationStatus,
        to newStatus: HomebrewPreparationStatus,
        reason: HomebrewPreparationStateTransitionReason
    ) {
        guard previousStatus != newStatus else { return }

        preparationTransitions.append(
            HomebrewPreparationStateTransition(
                optionID: option.id,
                optionName: option.name,
                previousStatus: previousStatus,
                newStatus: newStatus,
                reason: reason
            )
        )
    }

    private func synchronizeActionState() {
        let actionState = derivedActionState

        if self.actionState != actionState {
            self.actionState = actionState
        }
        preparationDidChange?()
    }

    private func initialPreparationStatus(for option: HomebrewOption) -> HomebrewPreparationStatus {
        switch option.preparationKind {
        case .setupRequired:
            .setupRequired
        case .downloadable:
            .readyToDownload
        }
    }
}

enum HomebrewCategoryFilter: CaseIterable, Hashable, Identifiable {
    case all
    case category(HomebrewCategory)

    var id: String {
        switch self {
        case .all:
            "all"
        case .category(let category):
            "category-\(category.rawValue)"
        }
    }

    static var allCases: [HomebrewCategoryFilter] {
        [.all] + HomebrewCategory.allCases.map(HomebrewCategoryFilter.category)
    }

    var title: String {
        switch self {
        case .all:
            String(localized: "chooseHomebrew.category.all")
        case .category(let category):
            category.title
        }
    }

    func includes(_ category: HomebrewCategory) -> Bool {
        switch self {
        case .all:
            true
        case .category(let filteredCategory):
            category == filteredCategory
        }
    }
}

enum HomebrewSortMode: CaseIterable, Hashable, Identifiable {
    case category
    case alphabetical

    var id: Self { self }

    var title: String {
        switch self {
        case .category:
            String(localized: "chooseHomebrew.sort.category")
        case .alphabetical:
            String(localized: "chooseHomebrew.sort.alphabetical")
        }
    }
}

private extension Array where Element == HomebrewOption {
    func sorted(using sortMode: HomebrewSortMode) -> [HomebrewOption] {
        switch sortMode {
        case .category:
            sorted { lhs, rhs in
                if lhs.category == rhs.category {
                    return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
                }

                return lhs.category < rhs.category
            }
        case .alphabetical:
            sorted { lhs, rhs in
                lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
        }
    }
}

private struct SelectedHomebrewPreparationState {
    let option: HomebrewOption
    let status: HomebrewPreparationStatus
}

private extension Array where Element == SelectedHomebrewPreparationState {
    var containsFailure: Bool {
        contains { state in
            if case .failed = state.status {
                return true
            }

            return false
        }
    }

    var containsDownloading: Bool {
        contains { state in
            if case .downloading = state.status {
                return true
            }

            return false
        }
    }

    var containsSaving: Bool {
        contains { state in
            if case .saving = state.status {
                return true
            }

            return false
        }
    }

    func contains(_ status: HomebrewPreparationStatus) -> Bool {
        contains { state in
            state.status == status
        }
    }

    func options(matching status: HomebrewPreparationStatus) -> [HomebrewOption] {
        compactMap { state in
            state.status == status ? state.option : nil
        }
    }
}
