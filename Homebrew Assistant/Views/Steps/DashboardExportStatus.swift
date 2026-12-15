// Display the selected card and transfer status above the dashboard actions.
import Foundation
internal import SwiftUI

struct DashboardExportStatus: View {
    let review: PreparedFileReview
    let state: SDExportState
    @State private var conflictingPath: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Divider()
            HStack(spacing: 12) {
                Label(review.volume.displayName, systemImage: "sdcard")
                    .font(.headline)
                    .lineLimit(1)
                    .help(review.volume.volumeURL.path)
                Spacer(minLength: 6)
                Text(review.totalBytes.formatted(.byteCount(style: .file)))
                    .monospacedDigit()
                    .fixedSize()
                if let free = review.volume.availableCapacityBytes, free >= 0, state != .verified {
                    LabeledContent(String(localized: "chooseHomebrew.review.available"),
                                   value: free.formatted(.byteCount(style: .file)))
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
            }
            if let conflictingPath {
                Label(String(localized: "chooseHomebrew.review.conflict"), systemImage: "exclamationmark.triangle")
                    .foregroundStyle(AppStatusStyle.failureForeground)
                Text(verbatim: conflictingPath).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
            }
            switch state {
            case .idle:
                if !review.isExportable {
                    Text(String(localized: "export.reviewOnly")).foregroundStyle(.secondary)
                } else if review.exceedsAvailableSpace {
                    Label(String(localized: "chooseHomebrew.review.spaceWarning"), systemImage: "exclamationmark.triangle")
                        .foregroundStyle(AppStatusStyle.failureForeground)
                } else {
                    Text(String(localized: "export.explanation")).foregroundStyle(.secondary)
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
                    .accessibilityIdentifier("homebrew.verified")
            }
        }
        .font(.callout)
        .padding(.horizontal, 18)
        .task(id: review.id) {
            conflictingPath = await review.firstConflictingPath()
        }
    }
}
