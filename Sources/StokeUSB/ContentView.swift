import KindleMTP
import SwiftUI

struct ContentView: View {
    @Bindable var viewModel: AppViewModel
    @State private var newFolderName: String = ""
    @State private var renameText: String = ""

    var body: some View {
        NavigationSplitView {
            SidebarView(viewModel: viewModel)
                .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 300)
        } detail: {
            VStack(spacing: 0) {
                if let errorMessage = viewModel.errorMessage {
                    ErrorBanner(message: errorMessage) {
                        viewModel.errorMessage = nil
                    }
                }

                if viewModel.connectedDevice != nil {
                    FileBrowserView(viewModel: viewModel)
                } else {
                    DisconnectedView(viewModel: viewModel)
                }

                if let progress = viewModel.transferProgress {
                    Divider()
                    TransferProgressBanner(
                        direction: viewModel.transferDirection,
                        progress: progress,
                        onCancel: { viewModel.cancelTransfer() }
                    )
                } else if let status = viewModel.statusMessage {
                    Divider()
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text(status)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Dismiss") {
                            viewModel.statusMessage = nil
                        }
                        .buttonStyle(.borderless)
                        .font(.caption)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.bar)
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button {
                    Task { await viewModel.navigateUp() }
                } label: {
                    Label("Back", systemImage: "chevron.left")
                }
                .disabled(viewModel.breadcrumbs.count <= 1 || viewModel.isTransferring)
                .help("Go to parent folder")
            }

            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    viewModel.presentUploadPanel()
                } label: {
                    Label("Upload", systemImage: "square.and.arrow.up")
                }
                .disabled(!viewModel.canMutateFiles)
                .help("Upload files or folders to Kindle (⌘U)")

                Button {
                    newFolderName = ""
                    viewModel.isShowingNewFolderSheet = true
                } label: {
                    Label("New Folder", systemImage: "folder.badge.plus")
                }
                .disabled(!viewModel.canMutateFiles)
                .help("Create a new folder (⇧⌘N)")

                Button {
                    Task { await viewModel.refreshCurrentFolder() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .disabled(viewModel.connectedDevice == nil || viewModel.isTransferring)
                .help("Refresh folder (⌘R)")
            }
        }
        .searchable(text: $viewModel.searchText, prompt: "Filter files")
        .sheet(isPresented: $viewModel.isShowingNewFolderSheet) {
            NamePromptSheet(
                title: "New Folder",
                placeholder: "Folder name",
                confirmLabel: "Create",
                text: $newFolderName
            ) { name in
                Task { await viewModel.createFolder(named: name) }
            }
        }
        .sheet(item: $viewModel.itemToRename) { item in
            NamePromptSheet(
                title: "Rename “\(item.name)”",
                placeholder: "New name",
                confirmLabel: "Rename",
                text: $renameText
            ) { newName in
                Task { await viewModel.rename(item, to: newName) }
            }
            .onAppear {
                renameText = item.name
            }
        }
        .alert(
            "Delete \(viewModel.itemsToDelete.count == 1 ? "“\(viewModel.itemsToDelete[0].name)”" : "\(viewModel.itemsToDelete.count) items")?",
            isPresented: $viewModel.isShowingDeleteConfirmation
        ) {
            Button("Delete", role: .destructive) {
                Task { await viewModel.performDelete() }
            }
            Button("Cancel", role: .cancel) {
                viewModel.itemsToDelete = []
            }
        } message: {
            Text("Items deleted from a Kindle over USB cannot be recovered from Trash.")
        }
        .task {
            await viewModel.start()
        }
    }
}

private struct ErrorBanner: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.callout)
                .textSelection(.enabled)
            Spacer()
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.orange.opacity(0.14))
        Divider()
    }
}

private struct NamePromptSheet: View {
    let title: String
    let placeholder: String
    let confirmLabel: String
    @Binding var text: String
    let onConfirm: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.headline)

            TextField(placeholder, text: $text)
                .textFieldStyle(.roundedBorder)
                .onSubmit(submit)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(confirmLabel, action: submit)
                    .keyboardShortcut(.defaultAction)
                    .disabled(StorageFormatting.sanitizedFilename(text) == nil)
            }
        }
        .padding(20)
        .frame(width: 340)
    }

    private func submit() {
        guard let clean = StorageFormatting.sanitizedFilename(text) else { return }
        dismiss()
        onConfirm(clean)
    }
}
