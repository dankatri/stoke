import KindleMTP
import SwiftUI

struct TransferProgressBanner: View {
    let direction: String
    let progress: TransferProgress
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("\(direction) “\(progress.itemName)”")
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    if progress.totalItems > 1 {
                        Text("\(min(progress.completedItems + 1, progress.totalItems)) of \(progress.totalItems)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    if progress.totalBytes > 0 {
                        Text("\(StorageFormatting.formatBytes(progress.bytesTransferred)) / \(StorageFormatting.formatBytes(progress.totalBytes))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }

                ProgressView(value: progress.fraction)
                    .progressViewStyle(.linear)
            }

            Button("Cancel", action: onCancel)
                .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }
}
