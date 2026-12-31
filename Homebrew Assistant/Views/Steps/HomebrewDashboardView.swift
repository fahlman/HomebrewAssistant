//
//  HomebrewDashboardView.swift
//  Homebrew Assistant
//
//  Purpose: Presents the Homebrew dashboard.
//  Owns: Dashboard layout, filter/sort controls, option cards, status display,
//  and progress display.
//  Does not own: Homebrew option metadata, public recipe catalog loading,
//  signed index verification, source policy, internal workflow behavior,
//  recipe preparation state, downloads, saves, verification, or workflow navigation.
//  Uses: HomebrewDashboardController for visible options, filter/sort state,
//  selection state updates, and preparation status mapping.
//

internal import SwiftUI

struct HomebrewDashboardView: View {
    @ObservedObject var controller: HomebrewDashboardController

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerSection
            controlSection
            hiddenFailureSummary
            optionCards
        }
    }

    @ViewBuilder
    private var hiddenFailureSummary: some View {
        ForEach(controller.hiddenFailureMessages, id: \.self) { message in
            Label(message, systemImage: "exclamationmark.triangle")
                .foregroundStyle(AppStatusStyle.failureForeground)
                .lineLimit(nil)
                .accessibilityIdentifier("homebrew.hiddenFailure")
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "chooseHomebrew.availableHomebrew.sectionTitle"))
                .font(.title2)
                .fontWeight(.semibold)

            Text(String(localized: "chooseHomebrew.availableHomebrew.description"))
                .foregroundStyle(.secondary)
                .lineLimit(nil)
        }
    }

    private var controlSection: some View {
        HStack(alignment: .center) {
            Spacer()

            filterMenu
            sortMenu
        }
    }

    private var optionCards: some View {
        VStack(spacing: 12) {
            ForEach(controller.visibleOptions) { option in
                HomebrewOptionCard(
                    option: option,
                    isSelected: selectionBinding(for: option),
                    status: controller.status(for: option),
                    archiveFiles: controller.archiveContents(for: option)
                )
                .accessibilityElement(children: .contain)
            }
        }
    }

    private func selectionBinding(for option: HomebrewOption) -> Binding<Bool> {
        Binding {
            controller.isSelected(option)
        } set: { isSelected in
            controller.setOption(option, isSelected: isSelected)
        }
    }

    private var filterMenu: some View {
        Picker(String(localized: "chooseHomebrew.filter.label"), selection: $controller.selectedCategoryFilter) {
            ForEach(HomebrewCategoryFilter.allCases) { filter in
                Text(filter.title)
                    .tag(filter)
            }
        }
        .pickerStyle(.menu)
    }

    private var sortMenu: some View {
        Picker(String(localized: "chooseHomebrew.sort.label"), selection: $controller.selectedSortMode) {
            ForEach(HomebrewSortMode.allCases) { sortMode in
                Text(sortMode.title)
                    .tag(sortMode)
            }
        }
        .pickerStyle(.menu)
    }
}

private struct HomebrewOptionCard: View {
    let option: HomebrewOption
    @Binding var isSelected: Bool
    let status: HomebrewPreparationStatus
    let archiveFiles: [PreparedFile]?
    @State private var showsContents = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Toggle("", isOn: $isSelected)
                .labelsHidden()
                .accessibilityLabel(option.name)
                .accessibilityIdentifier("homebrew.option.toggle.\(option.id.rawValue)")
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 10) {
                optionSummary
                statusSummary
                failureMessage
                progressView
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let archiveFiles {
                Button {
                    showsContents.toggle()
                } label: {
                    Image(systemName: "info.circle")
                        .font(.title3)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .help(String(localized: "archive.show"))
                .accessibilityLabel(String(localized: "archive.show"))
                .accessibilityValue(option.name)
                .accessibilityIdentifier("homebrew.zip.\(option.id.rawValue)")
                .popover(isPresented: $showsContents) {
                    ArchiveContentsView(name: option.name, files: archiveFiles)
                }
            }
        }
        .onChange(of: archiveFiles == nil) { _, missing in
            if missing { showsContents = false }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }

    private var optionSummary: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: option.systemImageName)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 4) {
                Text(option.name)
                    .font(.headline)

                Text(option.summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(nil)
            }
        }
    }

    private var statusSummary: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle()
                .fill(status.style)
                .frame(width: 8, height: 8)

            Text(status.title)
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(status.style)
        }
    }

    @ViewBuilder
    private var failureMessage: some View {
        if let failureMessage = status.failureMessage {
            Text(failureMessage)
                .font(.caption)
                .foregroundStyle(AppStatusStyle.failureForeground)
                .lineLimit(nil)
        }
    }

    @ViewBuilder
    private var progressView: some View {
        if let progressValue = status.progressValue {
            ProgressView(value: progressValue)
        }
    }
}
