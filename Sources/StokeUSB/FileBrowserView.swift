import AppKit
import KindleMTP
import SwiftUI
import UniformTypeIdentifiers

struct FileBrowserView: View {
    @Bindable var viewModel: AppViewModel
    @State private var isDropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            BreadcrumbBar(viewModel: viewModel)
            Divider()

            ZStack {
                if viewModel.isLoadingFolder && viewModel.items.isEmpty {
                    ProgressView("Loading folder…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if viewModel.displayedItems.isEmpty {
                    ContentUnavailableView {
                        Label(
                            viewModel.searchText.isEmpty ? "This Folder Is Empty" : "No Matching Files",
                            systemImage: viewModel.searchText.isEmpty ? "folder" : "magnifyingglass"
                        )
                    } description: {
                        Text(
                            viewModel.searchText.isEmpty
                                ? "Drag and drop books or folders here, or click Upload."
                                : "Try a different search term."
                        )
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    fileList
                }

                if isDropTargeted {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, dash: [8, 5]))
                        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                        .overlay {
                            VStack(spacing: 8) {
                                Image(systemName: "arrow.down.doc.fill")
                                    .font(.largeTitle)
                                    .foregroundStyle(Color.accentColor)
                                Text("Drop to upload to \(viewModel.breadcrumbs.last?.name ?? "Kindle")")
                                    .font(.headline)
                            }
                            .padding(20)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .padding(12)
                        .allowsHitTesting(false)
                }
            }
            .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                handleFileDrop(providers: providers, intoFolderID: viewModel.currentFolderID)
            }
        }
    }

    private var fileList: some View {
        VStack(spacing: 0) {
            SortHeaderBar(viewModel: viewModel)
            Divider()

            List(selection: $viewModel.selectedItemIDs) {
                ForEach(viewModel.displayedItems) { item in
                    FileRow(item: item)
                        .tag(item.id)
                }
            }
            // Handle double-click here: a tap gesture on the row would block List selection.
            .contextMenu(forSelectionType: UInt32.self) { ids in
                itemMenu(for: ids)
            } primaryAction: { ids in
                guard ids.count == 1, let item = viewModel.items.first(where: { ids.contains($0.id) }) else { return }
                if item.isFolder {
                    Task { await viewModel.openFolder(item) }
                } else {
                    viewModel.downloadItem(item)
                }
            }
            .listStyle(.inset(alternatesRowBackgrounds: true))
            .onDeleteCommand {
                let targets = viewModel.selectedItems
                if !targets.isEmpty {
                    viewModel.confirmDelete(targets)
                }
            }
        }
    }

    @ViewBuilder
    private func itemMenu(for ids: Set<UInt32>) -> some View {
        let targets = viewModel.items.filter { ids.contains($0.id) }
        if let item = targets.first {
            if targets.count == 1 {
                if item.isFolder {
                    Button("Open") {
                        Task { await viewModel.openFolder(item) }
                    }
                } else {
                    Button("Download to Mac…") {
                        viewModel.downloadItem(item)
                    }
                }
                Divider()
                Button("Rename…") {
                    viewModel.itemToRename = item
                }
            } else {
                let fileCount = targets.filter { !$0.isFolder }.count
                if fileCount > 0 {
                    Button("Download \(fileCount) \(fileCount == 1 ? "File" : "Files") to Mac…") {
                        viewModel.downloadItems(targets)
                    }
                    Divider()
                }
            }
            Button("Delete…", role: .destructive) {
                viewModel.confirmDelete(targets)
            }
        }
    }

    private func handleFileDrop(providers: [NSItemProvider], intoFolderID folderID: UInt32) -> Bool {
        guard viewModel.canMutateFiles else { return false }
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !fileProviders.isEmpty else { return false }

        Task {
            var urls: [URL] = []
            for provider in fileProviders {
                if let url = await loadFileURL(from: provider) {
                    urls.append(url)
                }
            }
            if !urls.isEmpty {
                await viewModel.uploadURLs(urls, intoFolderID: folderID)
            }
        }
        return true
    }

    private func loadFileURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                    continuation.resume(returning: url)
                } else if let url = item as? URL {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}

private struct BreadcrumbBar: View {
    @Bindable var viewModel: AppViewModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(Array(viewModel.breadcrumbs.enumerated()), id: \.element.id) { index, crumb in
                    if index > 0 {
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    Button {
                        Task { await viewModel.navigateToBreadcrumb(crumb) }
                    } label: {
                        Text(crumb.name)
                            .font(.callout)
                            .fontWeight(index == viewModel.breadcrumbs.count - 1 ? .semibold : .regular)
                            .foregroundStyle(index == viewModel.breadcrumbs.count - 1 ? .primary : .secondary)
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.isTransferring)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .background(.bar)
    }
}

private struct SortHeaderBar: View {
    @Bindable var viewModel: AppViewModel

    var body: some View {
        HStack {
            sortButton("Name", order: .name)
            Spacer()
            sortButton("Size", order: .size)
                .frame(width: 90, alignment: .trailing)
            sortButton("Modified", order: .dateModified)
                .frame(width: 150, alignment: .trailing)
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 20)
        .padding(.vertical, 6)
        .background(.background)
    }

    private func sortButton(_ title: String, order: FileSortOrder) -> some View {
        Button {
            if viewModel.sortOrder == order {
                viewModel.sortAscending.toggle()
            } else {
                viewModel.sortOrder = order
                viewModel.sortAscending = true
            }
        } label: {
            HStack(spacing: 3) {
                Text(title)
                if viewModel.sortOrder == order {
                    Image(systemName: viewModel.sortAscending ? "chevron.up" : "chevron.down")
                        .font(.caption2)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

private struct FileRow: View {
    let item: MTPFileItem

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: iconForItem(item))
                .resizable()
                .frame(width: 20, height: 20)

            Text(item.name)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer()

            Text(item.isFolder ? "—" : StorageFormatting.formatBytes(item.size))
                .font(.callout)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .frame(width: 90, alignment: .trailing)

            Text(item.modifiedAt.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "—")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(width: 150, alignment: .trailing)
        }
        .padding(.vertical, 2)
    }

    private func iconForItem(_ item: MTPFileItem) -> NSImage {
        if item.isFolder {
            return NSWorkspace.shared.icon(for: .folder)
        }
        if !item.fileExtension.isEmpty, let utType = UTType(filenameExtension: item.fileExtension) {
            return NSWorkspace.shared.icon(for: utType)
        }
        return NSWorkspace.shared.icon(for: .data)
    }
}
