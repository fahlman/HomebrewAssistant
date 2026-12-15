// Display a session snapshot without opening the card or staging directory.
import Foundation
internal import SwiftUI

struct PreparedFileReviewView: View {
    let review: PreparedFileReview
    @ObservedObject var session: WorkflowSessionController
    @State private var conflictingPath: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(String(localized: "chooseHomebrew.review.title"))
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 12) {
                Image(systemName: "sdcard")
                    .font(.largeTitle)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: review.volume.displayName).font(.headline)
                    Text(verbatim: review.volume.volumeURL.path)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            Grid(alignment: .leading, horizontalSpacing: 32, verticalSpacing: 6) {
                GridRow {
                    Text(String(localized: "chooseHomebrew.review.available"))
                    Text(String(localized: "chooseHomebrew.review.capacity"))
                    Text(String(localized: "chooseHomebrew.review.files"))
                    Text(String(localized: "chooseHomebrew.review.size"))
                }
                .foregroundStyle(.secondary)
                GridRow {
                    Text(bytes(review.volume.availableCapacityBytes))
                    Text(bytes(review.volume.totalCapacityBytes))
                    Text(review.fileCount.formatted())
                    Text(bytes(review.totalBytes))
                }
                .monospacedDigit()
            }
            if review.exceedsAvailableSpace && session.exportState != .verified {
                Label(String(localized: "chooseHomebrew.review.spaceWarning"), systemImage: "exclamationmark.triangle")
                    .foregroundStyle(AppStatusStyle.failureForeground)
            }
            if let conflictingPath {
                VStack(alignment: .leading, spacing: 4) {
                    Label(String(localized: "chooseHomebrew.review.conflict"), systemImage: "exclamationmark.triangle")
                        .foregroundStyle(AppStatusStyle.failureForeground)
                    Text(verbatim: conflictingPath)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
            }
            List {
                ForEach(review.groups) { group in
                    Section {
                        ForEach(group.files, id: \.path) { file in
                            HStack(alignment: .firstTextBaseline) {
                                Text(verbatim: file.path)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 12)
                                Text(bytes(file.byteCount))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                    .fixedSize()
                            }
                            .accessibilityElement(children: .combine)
                        }
                    } header: {
                        Text(verbatim: group.name)
                    }
                }
            }
            .listStyle(.inset)
            .accessibilityIdentifier("review.preparedFiles")
            exportFooter
        }
        .interactiveDismissDisabled(session.exportState.isWorking)
        .task(id: review.id) {
            conflictingPath = await review.firstConflictingPath()
        }
        .padding(24)
        .frame(minWidth: 540, idealWidth: 620, minHeight: 480, idealHeight: 560)
    }

    private var exportFooter: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch session.exportState {
            case .idle:
                if review.isExportable {
                    Text(String(localized: "export.explanation"))
                        .foregroundStyle(.secondary)
                } else {
                    Text(String(localized: "export.reviewOnly"))
                        .foregroundStyle(.secondary)
                }
            case .working(let progress):
                ProgressView(value: progress.fraction) {
                    HStack {
                        Text(progress.phase.title)
                        Text(verbatim: progress.path).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Text(verbatim: "\(progress.index + 1) / \(progress.count)").monospacedDigit()
                    }
                }
            case .failed(let failure, let path):
                Label(failure.message, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(AppStatusStyle.failureForeground)
                if let path {
                    Text(verbatim: path).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                }
                Text(String(localized: "export.partial")).foregroundStyle(.secondary)
            case .verified:
                Label(String(localized: "export.success"), systemImage: "checkmark.circle.fill")
                    .foregroundStyle(AppStatusStyle.successForeground)
            }
            HStack {
                Spacer()
                if session.exportState.isWorking {
                    Button(String(localized: "export.cancel"), action: session.cancelExport)
                        .keyboardShortcut(.cancelAction)
                } else {
                    Button(session.exportState == .verified
                           ? String(localized: "export.done")
                           : String(localized: "chooseHomebrew.review.close")) { dismiss() }
                        .keyboardShortcut(.cancelAction)
                        .accessibilityIdentifier("review.close")
                    if review.isExportable && session.exportState != .verified {
                        Button(String(localized: "export.write")) {
                            session.writeAndVerify(reviewID: review.id)
                        }
                        .accessibilityIdentifier("review.write")
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func bytes(_ count: Int64?) -> String {
        guard let count, count >= 0 else { return String(localized: "sdSelection.metadata.unknown") }
        return count.formatted(.byteCount(style: .file))
    }
}
