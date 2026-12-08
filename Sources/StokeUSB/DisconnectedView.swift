import SwiftUI

struct DisconnectedView: View {
    @Bindable var viewModel: AppViewModel

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "book.pages.fill")
                .font(.system(size: 52))
                .foregroundStyle(Color.accentColor)
                .symbolRenderingMode(.hierarchical)

            VStack(spacing: 6) {
                Text("Connect Your Kindle")
                    .font(.title2.weight(.semibold))
                Text("Plug in your Kindle with a USB data cable to browse and transfer books.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }

            Button {
                Task { await viewModel.scanAndAutoConnect() }
            } label: {
                if viewModel.isScanning {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Scanning…")
                    }
                    .frame(minWidth: 140)
                } else {
                    Label("Scan for Kindle", systemImage: "arrow.clockwise")
                        .frame(minWidth: 140)
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(viewModel.isScanning)

            VStack(alignment: .leading, spacing: 8) {
                TipRow(icon: "lock.open", text: "Unlock your Kindle if it has a passcode.")
                TipRow(icon: "cable.connector", text: "Make sure your USB cable supports data transfer, not just charging.")
                TipRow(icon: "app.badge.checkmark", text: "Close Photos, Image Capture, or Amazon Send to Kindle if the device appears busy.")
            }
            .padding(16)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
            .frame(maxWidth: 440)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct TipRow: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
                .frame(width: 16)
            Text(text)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}
