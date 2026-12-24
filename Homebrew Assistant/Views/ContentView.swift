// The dashboard owns the active card. The sheet only owns a proposed replacement.
internal import SwiftUI

struct ContentView: View {
    @StateObject private var session = WorkflowSessionController()

    var body: some View {
        VStack(spacing: 0) {
            cardBar
            Divider()
            ScrollView {
                HomebrewDashboardView(controller: session.homebrewDashboardController)
                    .padding(20)
            }
            .disabled(session.exportState.isWorking)
            if let review = session.fileReview {
                DashboardExportStatus(review: review, state: session.exportState)
                    .id(review.id)
            }
            if !session.actions.isEmpty {
                Divider()
                HStack {
                    Spacer()
                    WorkflowActionButtons(actions: session.actions)
                }
                .padding(16)
            }
        }
        .frame(minWidth: 610, minHeight: 500)
        .sheet(item: Binding(
            get: { session.cardPicker },
            set: { if $0 == nil { session.cancelCardPicker() } }
        )) { candidate in
            DiskAccessView(
                controller: candidate,
                onReady: { session.acceptCard(candidate) },
                onCancel: session.cancelCardPicker
            )
        }
        .onAppear {
            if session.volume == nil { session.presentCardPicker() }
        }
        .onDisappear { session.endSession() }
    }

    private var cardBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "sdcard")
                .font(.title2)
                .accessibilityHidden(true)
            if let card = session.volume {
                Text(verbatim: card.displayName)
                    .font(.headline)
                    .lineLimit(1)
                    .help(card.volumeURL.path)
                    .accessibilityIdentifier("dashboard.cardName")
                if let free = card.availableCapacityBytes, free >= 0, session.exportState != .verified {
                    LabeledContent(String(localized: "chooseHomebrew.review.available"),
                                   value: free.formatted(.byteCount(style: .file)))
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
            } else {
                Text(String(localized: "sdSelection.none"))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(session.volume == nil
                   ? String(localized: "sdSelection.chooseSDCard.button")
                   : String(localized: "sdSelection.change.button"),
                   action: session.presentCardPicker)
                .accessibilityIdentifier("dashboard.chooseCard")
                .disabled(session.exportState.isWorking)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }
}

struct WorkflowActionButtons: View {
    let actions: [WorkflowStepAction]

    var body: some View {
        ForEach(actions, id: \.titleKey) { action in
            Button(title(for: action), action: action.perform)
                .disabled(!action.isEnabled)
                .accessibilityIdentifier("bottom.contextual.\(action.titleKey)")
        }
    }

    private func title(for action: WorkflowStepAction) -> String {
        let format = String(localized: String.LocalizationValue(action.titleKey))
        guard !action.titleArguments.isEmpty else { return format }
        return String(format: format, locale: Locale.current, arguments: action.titleArguments)
    }
}

#Preview {
    ContentView()
}
