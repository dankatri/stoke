import KindleMTP
import SwiftUI

struct SidebarView: View {
    @Bindable var viewModel: AppViewModel

    var body: some View {
        List {
            Section("Device") {
                if let device = viewModel.connectedDevice {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            Image(systemName: device.descriptor.isKindle ? "book.closed.fill" : "externaldrive.fill")
                                .font(.title2)
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 32, height: 32)
                                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))

                            VStack(alignment: .leading, spacing: 2) {
                                Text(device.displayName)
                                    .font(.headline)
                                    .lineLimit(1)
                                if !device.manufacturer.isEmpty {
                                    Text(device.manufacturer)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }

                        if device.totalCapacity > 0 {
                            VStack(alignment: .leading, spacing: 4) {
                                ProgressView(value: device.usedFraction)
                                    .tint(device.usedFraction > 0.9 ? .orange : .accentColor)

                                HStack {
                                    Text("\(StorageFormatting.formatBytes(device.totalFreeSpace)) free")
                                    Spacer()
                                    Text("of \(StorageFormatting.formatBytes(device.totalCapacity))")
                                }
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 6)
                } else {
                    HStack(spacing: 8) {
                        Image(systemName: "cable.connector.slash")
                            .foregroundStyle(.secondary)
                        Text(viewModel.isScanning ? "Scanning USB…" : "No Kindle Connected")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }

            if let device = viewModel.connectedDevice {
                Section("Quick Access") {
                    if viewModel.documentsFolderID != nil {
                        Button {
                            Task { await viewModel.navigateToDocuments() }
                        } label: {
                            Label("Documents", systemImage: "books.vertical")
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        Task { await viewModel.navigateToRoot() }
                    } label: {
                        Label("All Storage", systemImage: "internaldrive")
                    }
                    .buttonStyle(.plain)
                }

                if device.storages.count > 1 {
                    Section("Volumes") {
                        ForEach(device.storages) { storage in
                            Button {
                                Task { await viewModel.selectStorage(storage.id) }
                            } label: {
                                HStack {
                                    Label(storage.description, systemImage: "externaldrive")
                                    Spacer()
                                    if viewModel.selectedStorageID == storage.id {
                                        Image(systemName: "checkmark")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            if viewModel.availableDevices.count > 1 {
                Section("Other USB Devices") {
                    ForEach(viewModel.availableDevices) { descriptor in
                        Button {
                            Task { await viewModel.connect(to: descriptor) }
                        } label: {
                            HStack {
                                Label(
                                    descriptor.productName.isEmpty ? "MTP Device" : descriptor.productName,
                                    systemImage: descriptor.isKindle ? "book.closed" : "externaldrive"
                                )
                                Spacer()
                                if viewModel.connectedDevice?.id == descriptor.id {
                                    Circle()
                                        .fill(.green)
                                        .frame(width: 7, height: 7)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                Divider()
                HStack {
                    Button {
                        Task { await viewModel.scanAndAutoConnect() }
                    } label: {
                        Label("Scan USB", systemImage: "antenna.radiowaves.left.and.right")
                            .font(.callout)
                    }
                    .buttonStyle(.borderless)
                    .disabled(viewModel.isScanning || viewModel.isTransferring)

                    Spacer()

                    if viewModel.connectedDevice != nil {
                        Button("Disconnect") {
                            Task { await viewModel.disconnect() }
                        }
                        .buttonStyle(.borderless)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .disabled(viewModel.isTransferring)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
        }
    }
}
