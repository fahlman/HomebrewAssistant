// Inspect the files accepted by the ZIP reader. Never reopen an archive from the UI.
import Foundation
internal import SwiftUI

struct ArchiveContentsView: View {
    let name: String
    let files: [PreparedFile]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "doc.zipper")
                    .font(.title)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "archive.title")).font(.headline)
                    Text(verbatim: name).foregroundStyle(.secondary)
                }
            }
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(files, id: \.path) { file in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(verbatim: file.path)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            Text(file.byteCount.formatted(.byteCount(style: .file)))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .fixedSize()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.trailing, 8)
            }
            .frame(height: min(260, max(56, CGFloat(files.count) * 30)))
            Divider()
            HStack {
                LabeledContent(String(localized: "chooseHomebrew.review.files"), value: files.count.formatted())
                    .fixedSize()
                Spacer()
                LabeledContent(String(localized: "archive.expanded"),
                               value: files.reduce(Int64.zero) { $0 + $1.byteCount }.formatted(.byteCount(style: .file)))
                    .fixedSize()
            }
            .font(.callout)
        }
        .padding(16)
        .frame(width: 420)
        .accessibilityIdentifier("homebrew.zip.contents")
    }
}
