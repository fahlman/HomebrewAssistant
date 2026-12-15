// Display a session snapshot without opening the card or staging directory.
import Foundation
internal import SwiftUI

struct PreparedFileReviewView: View {
    let review: PreparedFileReview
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
            if review.exceedsAvailableSpace {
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
            HStack(spacing: 24) {
                Text(String(localized: "chooseHomebrew.review.readOnly"))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button(String(localized: "chooseHomebrew.review.close")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("review.close")
            }
        }
        .task(id: review.id) {
            conflictingPath = await review.firstConflictingPath()
        }
        .padding(24)
        .frame(minWidth: 520, idealWidth: 600, minHeight: 420, idealHeight: 520)
    }

    private func bytes(_ count: Int64?) -> String {
        guard let count, count >= 0 else { return String(localized: "sdSelection.metadata.unknown") }
        return count.formatted(.byteCount(style: .file))
    }
}
