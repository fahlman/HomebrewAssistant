//
//  WorkflowDetailView.swift
//  Homebrew Assistant
//
//  Purpose: Routes the selected fixed workflow item to the correct detail view.
//  Owns: Detail-view routing for fixed workflow steps and the no-selection
//  placeholder.
//  Does not own: Workflow decisions, service work, recipe parsing, downloads,
//  writing, verification, or file operations.
//  Uses: WorkflowCoordinator, SDSelectionController, and
//  HomebrewDashboardController for state, and routes to DiskAccessView and
//  HomebrewDashboardView.
//

internal import SwiftUI

struct WorkflowDetailView: View {
    @ObservedObject var coordinator: WorkflowCoordinator
    @ObservedObject var sdSelectionController: SDSelectionController
    @ObservedObject var homebrewDashboardController: HomebrewDashboardController

    let receipt: PreparedFileReview?

    var body: some View {
        ScrollView {
            Group {
                if let selectedItem = coordinator.selectedItem {
                    detailView(for: selectedItem)
                } else {
                    ContentUnavailableView(
                        String(localized: "workflow.detail.noStepSelected.title"),
                        systemImage: "sidebar.left",
                        description: Text(String(localized: "workflow.detail.noStepSelected.description"))
                    )
                }
            }
            .frame(maxWidth: 560, alignment: .topLeading)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(55)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func detailView(for item: WorkflowItem) -> some View {
        switch item {
        case .fixed(let fixedStep):
            fixedStepView(for: fixedStep)
        }
    }

    @ViewBuilder
    private func fixedStepView(for fixedStep: FixedStep) -> some View {
        switch fixedStep {
        case .sdCardSelection:
            DiskAccessView(controller: sdSelectionController)
        case .chooseItems:
            HomebrewDashboardView(controller: homebrewDashboardController)
        case .finished:
            if let receipt {
                VStack(alignment: .leading, spacing: 14) {
                    Label(String(localized: "export.success"), systemImage: "checkmark.circle.fill")
                        .font(.title2.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(verbatim: receipt.volume.displayName).font(.headline)
                    ForEach(receipt.groups) { group in
                        Text(verbatim: group.name)
                    }
                    LabeledContent(String(localized: "chooseHomebrew.review.files"), value: receipt.fileCount.formatted())
                    LabeledContent(String(localized: "chooseHomebrew.review.size"), value: receipt.totalBytes.formatted(.byteCount(style: .file)))
                    #if DEBUG
                    if sdSelectionController.simulatedCard != nil {
                        Text(String(localized: "sdSelection.simulated.help"))
                    } else {
                        Text(String(localized: "workflow.finished.ejectHelp"))
                    }
                    #else
                    Text(String(localized: "workflow.finished.ejectHelp"))
                    #endif
                }
            }
        }
    }
}
