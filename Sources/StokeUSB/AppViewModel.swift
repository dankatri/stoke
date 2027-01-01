import AppKit
import Foundation
import KindleMTP
import Observation

@MainActor
@Observable
final class AppViewModel {
    var availableDevices: [MTPDeviceDescriptor] = []
    var connectedDevice: MTPConnectedDevice?
    var selectedStorageID: UInt32?
    var breadcrumbs: [MTPBreadcrumb] = []
    var items: [MTPFileItem] = []
    var selectedItemIDs: Set<UInt32> = []

    var searchText: String = ""
    var sortOrder: FileSortOrder = .name
    var sortAscending: Bool = true

    var isScanning: Bool = false
    var isLoadingFolder: Bool = false
    var transferProgress: TransferProgress?
    var transferDirection: String = ""
    var errorMessage: String?
    var statusMessage: String?

    var isShowingNewFolderSheet: Bool = false
    var itemToRename: MTPFileItem?
    var itemsToDelete: [MTPFileItem] = []
    var isShowingDeleteConfirmation: Bool = false

    var documentsFolderID: UInt32?

    private let client = MTPClient()
    private let usbMonitor = USBDeviceMonitor()
    private var cancellationToken: TransferCancellationToken?
    private var hasStarted = false
    private let autoStart: Bool

    init(autoStart: Bool = true) {
        self.autoStart = autoStart
    }

    var isTransferring: Bool {
        transferProgress != nil
    }

    var canMutateFiles: Bool {
        connectedDevice != nil && selectedStorageID != nil && !isTransferring
    }

    var currentFolderID: UInt32 {
        breadcrumbs.last?.id ?? MTPFileItem.rootFolderID
    }

    var displayedItems: [MTPFileItem] {
        let filtered: [MTPFileItem]
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty {
            filtered = items
        } else {
            filtered = items.filter { $0.name.localizedCaseInsensitiveContains(query) }
        }
        return StorageFormatting.sortItems(filtered, by: sortOrder, ascending: sortAscending)
    }

    var selectedItems: [MTPFileItem] {
        items.filter { selectedItemIDs.contains($0.id) }
    }

    func start() async {
        guard autoStart, !hasStarted else { return }
        hasStarted = true

        usbMonitor.start { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, !self.isTransferring else { return }
                await self.handleUSBTopologyChange()
            }
        }

        await scanAndAutoConnect()
    }

    func stop() {
        usbMonitor.stop()
    }

    func scanAndAutoConnect() async {
        guard !isScanning else { return }
        isScanning = true
        errorMessage = nil
        defer { isScanning = false }

        do {
            let detected = try await client.detectDevices()
            availableDevices = detected

            if let current = connectedDevice {
                if !detected.contains(where: { $0.id == current.id }) {
                    await disconnect()
                }
            }

            if connectedDevice == nil, let first = detected.first {
                await connect(to: first)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func connect(to descriptor: MTPDeviceDescriptor) async {
        isScanning = true
        errorMessage = nil
        statusMessage = nil
        defer { isScanning = false }

        do {
            let device = try await client.connect(to: descriptor)
            connectedDevice = device
            selectedStorageID = device.primaryStorage?.id
            breadcrumbs = [MTPBreadcrumb(id: MTPFileItem.rootFolderID, name: device.displayName)]
            selectedItemIDs = []
            documentsFolderID = nil

            await loadCurrentFolder()
            // Remember the Kindle `documents` folder for one-click sidebar access.
            if let docs = items.first(where: { $0.isFolder && $0.name.caseInsensitiveCompare("documents") == .orderedSame }) {
                documentsFolderID = docs.id
            }
        } catch {
            connectedDevice = nil
            selectedStorageID = nil
            items = []
            errorMessage = error.localizedDescription
        }
    }

    func disconnect() async {
        await client.disconnect()
        connectedDevice = nil
        selectedStorageID = nil
        breadcrumbs = []
        items = []
        selectedItemIDs = []
        documentsFolderID = nil
        statusMessage = nil
    }

    func selectStorage(_ storageID: UInt32) async {
        guard let device = connectedDevice, selectedStorageID != storageID else { return }
        selectedStorageID = storageID
        breadcrumbs = [MTPBreadcrumb(id: MTPFileItem.rootFolderID, name: device.displayName)]
        selectedItemIDs = []
        await loadCurrentFolder()
    }

    func openFolder(_ item: MTPFileItem) async {
        guard item.isFolder else { return }
        breadcrumbs.append(MTPBreadcrumb(id: item.id, name: item.name))
        selectedItemIDs = []
        searchText = ""
        await loadCurrentFolder()
    }

    func navigateToRoot() async {
        guard let device = connectedDevice else { return }
        breadcrumbs = [MTPBreadcrumb(id: MTPFileItem.rootFolderID, name: device.displayName)]
        selectedItemIDs = []
        searchText = ""
        await loadCurrentFolder()
    }

    func navigateToDocuments() async {
        guard let device = connectedDevice, let docsID = documentsFolderID else { return }
        breadcrumbs = [
            MTPBreadcrumb(id: MTPFileItem.rootFolderID, name: device.displayName),
            MTPBreadcrumb(id: docsID, name: "documents")
        ]
        selectedItemIDs = []
        searchText = ""
        await loadCurrentFolder()
    }

    func navigateToBreadcrumb(_ crumb: MTPBreadcrumb) async {
        guard let idx = breadcrumbs.firstIndex(where: { $0.id == crumb.id }) else { return }
        breadcrumbs = Array(breadcrumbs.prefix(idx + 1))
        selectedItemIDs = []
        await loadCurrentFolder()
    }

    func navigateUp() async {
        guard breadcrumbs.count > 1 else { return }
        breadcrumbs.removeLast()
        selectedItemIDs = []
        await loadCurrentFolder()
    }

    func refreshCurrentFolder() async {
        await loadCurrentFolder()
        await refreshStorageUsage()
    }

    func createFolder(named name: String) async {
        guard let storageID = selectedStorageID else { return }
        errorMessage = nil
        do {
            _ = try await client.createFolder(name: name, storageID: storageID, parentID: currentFolderID)
            statusMessage = "Created folder “\(name)”"
            await loadCurrentFolder()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func rename(_ item: MTPFileItem, to newName: String) async {
        errorMessage = nil
        do {
            try await client.renameItem(id: item.id, newName: newName)
            statusMessage = "Renamed to “\(newName)”"
            await loadCurrentFolder()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func confirmDelete(_ targets: [MTPFileItem]) {
        guard !targets.isEmpty else { return }
        itemsToDelete = targets
        isShowingDeleteConfirmation = true
    }

    func performDelete() async {
        let targets = itemsToDelete
        itemsToDelete = []
        guard !targets.isEmpty else { return }

        errorMessage = nil
        var deletedCount = 0
        for item in targets {
            do {
                try await client.deleteItem(id: item.id)
                deletedCount += 1
            } catch {
                errorMessage = "Could not delete “\(item.name)”: \(error.localizedDescription)"
                break
            }
        }
        if deletedCount > 0 {
            statusMessage = deletedCount == 1 ? "Deleted 1 item" : "Deleted \(deletedCount) items"
        }
        selectedItemIDs = []
        await refreshCurrentFolder()
    }

    func presentUploadPanel() {
        guard canMutateFiles else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "Upload to Kindle"
        panel.message = "Choose books, documents, or folders to copy to the current Kindle folder."

        if panel.runModal() == .OK, !panel.urls.isEmpty {
            let urls = panel.urls
            Task { await uploadURLs(urls, intoFolderID: currentFolderID) }
        }
    }

    func uploadURLs(_ urls: [URL], intoFolderID targetFolderID: UInt32? = nil) async {
        guard let storageID = selectedStorageID, !isTransferring else { return }
        let destinationParentID = targetFolderID ?? currentFolderID
        errorMessage = nil
        statusMessage = nil

        let token = TransferCancellationToken()
        cancellationToken = token
        transferDirection = "Uploading"

        // Count total files upfront for accurate multi-file progress.
        let totalFiles = countUploadableFiles(in: urls)
        var completedFiles = 0

        transferProgress = TransferProgress(
            itemName: urls.first?.lastPathComponent ?? "Files",
            bytesTransferred: 0,
            totalBytes: 0,
            completedItems: 0,
            totalItems: max(totalFiles, 1)
        )

        defer {
            transferProgress = nil
            transferDirection = ""
            cancellationToken = nil
        }

        do {
            for url in urls {
                if token.isCancelled { throw MTPError.cancelled }
                let didStartScope = url.startAccessingSecurityScopedResource()
                defer { if didStartScope { url.stopAccessingSecurityScopedResource() } }

                completedFiles = try await uploadRecursively(
                    url: url,
                    storageID: storageID,
                    parentID: destinationParentID,
                    completedSoFar: completedFiles,
                    totalFiles: max(totalFiles, 1),
                    token: token
                )
            }
            statusMessage = completedFiles == 1 ? "Uploaded 1 file" : "Uploaded \(completedFiles) files"
        } catch MTPError.cancelled {
            statusMessage = "Upload cancelled"
        } catch {
            errorMessage = error.localizedDescription
        }

        await refreshCurrentFolder()
    }

    func downloadItem(_ item: MTPFileItem) {
        guard !item.isFolder, !isTransferring else { return }

        let panel = NSSavePanel()
        panel.nameFieldStringValue = item.name
        panel.canCreateDirectories = true
        panel.prompt = "Save"

        if panel.runModal() == .OK, let destURL = panel.url {
            Task { await performDownloads([(item, destURL)]) }
        }
    }

    func downloadItems(_ items: [MTPFileItem]) {
        let files = items.filter { !$0.isFolder }
        guard !files.isEmpty, !isTransferring else { return }

        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Download"
        panel.message = "Choose a folder to save \(files.count) files to."

        guard panel.runModal() == .OK, let directory = panel.url else { return }

        var reserved: Set<String> = []
        var downloads: [(item: MTPFileItem, destinationURL: URL)] = []
        for file in files {
            let url = StorageFormatting.availableURL(for: file.name, in: directory, reserved: reserved)
            reserved.insert(url.lastPathComponent.lowercased())
            downloads.append((file, url))
        }
        Task { await performDownloads(downloads) }
    }

    func cancelTransfer() {
        cancellationToken?.cancel()
    }

    // MARK: - Private helpers

    private func handleUSBTopologyChange() async {
        do {
            let detected = try await client.detectDevices()
            availableDevices = detected

            if let current = connectedDevice {
                let stillPresent = detected.contains { $0.id == current.id }
                if !stillPresent {
                    await disconnect()
                    if let replacement = detected.first {
                        await connect(to: replacement)
                    }
                }
            } else if let first = detected.first {
                await connect(to: first)
            }
        } catch {
            // Transient scan error during USB enumeration; user can manually refresh if needed.
        }
    }

    private func loadCurrentFolder() async {
        guard let storageID = selectedStorageID else { return }
        isLoadingFolder = true
        defer { isLoadingFolder = false }

        do {
            items = try await client.listChildren(storageID: storageID, parentID: currentFolderID)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func refreshStorageUsage() async {
        do {
            connectedDevice = try await client.refreshDeviceInfo()
        } catch {
            // Non-fatal: keep existing storage info.
        }
    }

    private func performDownloads(_ downloads: [(item: MTPFileItem, destinationURL: URL)]) async {
        errorMessage = nil
        statusMessage = nil

        let token = TransferCancellationToken()
        cancellationToken = token
        transferDirection = "Downloading"

        defer {
            transferProgress = nil
            transferDirection = ""
            cancellationToken = nil
        }

        var completed = 0
        do {
            for (item, destinationURL) in downloads {
                if token.isCancelled { throw MTPError.cancelled }
                let itemName = item.name
                let index = completed
                let total = downloads.count
                transferProgress = TransferProgress(
                    itemName: itemName,
                    bytesTransferred: 0,
                    totalBytes: item.size,
                    completedItems: index,
                    totalItems: total
                )
                try await client.downloadFile(
                    itemID: item.id,
                    destinationURL: destinationURL,
                    cancellationToken: token
                ) { [weak self] sent, size in
                    Task { @MainActor [weak self] in
                        self?.transferProgress = TransferProgress(
                            itemName: itemName,
                            bytesTransferred: sent,
                            totalBytes: size,
                            completedItems: index,
                            totalItems: total
                        )
                    }
                }
                completed += 1
            }
            statusMessage = downloads.count == 1
                ? "Saved “\(downloads[0].item.name)”"
                : "Saved \(completed) files"
        } catch MTPError.cancelled {
            statusMessage = "Download cancelled"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func uploadRecursively(
        url: URL,
        storageID: UInt32,
        parentID: UInt32,
        completedSoFar: Int,
        totalFiles: Int,
        token: TransferCancellationToken
    ) async throws -> Int {
        if token.isCancelled { throw MTPError.cancelled }

        let name = url.lastPathComponent
        if StorageFormatting.shouldSkipLocalFile(named: name) {
            return completedSoFar
        }

        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else {
            return completedSoFar
        }

        if isDir.boolValue {
            let existing = try await client.listChildren(storageID: storageID, parentID: parentID)
            let folderID: UInt32
            if let match = existing.first(where: { $0.isFolder && $0.name == name }) {
                folderID = match.id
            } else {
                folderID = try await client.createFolder(name: name, storageID: storageID, parentID: parentID)
            }

            let children = try FileManager.default.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )
            var count = completedSoFar
            for child in children {
                count = try await uploadRecursively(
                    url: child,
                    storageID: storageID,
                    parentID: folderID,
                    completedSoFar: count,
                    totalFiles: totalFiles,
                    token: token
                )
            }
            return count
        } else {
            let currentCompleted = completedSoFar
            _ = try await client.uploadFile(
                localURL: url,
                storageID: storageID,
                parentID: parentID,
                cancellationToken: token
            ) { [weak self] sent, total in
                Task { @MainActor [weak self] in
                    self?.transferProgress = TransferProgress(
                        itemName: name,
                        bytesTransferred: sent,
                        totalBytes: total,
                        completedItems: currentCompleted,
                        totalItems: totalFiles
                    )
                }
            }
            return completedSoFar + 1
        }
    }

    private func countUploadableFiles(in urls: [URL]) -> Int {
        var total = 0
        for url in urls {
            let name = url.lastPathComponent
            if StorageFormatting.shouldSkipLocalFile(named: name) { continue }

            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                if let enumerator = FileManager.default.enumerator(
                    at: url,
                    includingPropertiesForKeys: [.isRegularFileKey],
                    options: [.skipsHiddenFiles]
                ) {
                    for case let fileURL as URL in enumerator {
                        if StorageFormatting.shouldSkipLocalFile(named: fileURL.lastPathComponent) { continue }
                        let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey])
                        if values?.isRegularFile == true {
                            total += 1
                        }
                    }
                }
            } else {
                total += 1
            }
        }
        return total
    }
}
