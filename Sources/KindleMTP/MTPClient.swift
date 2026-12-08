import CMTP
import Foundation

public final class TransferCancellationToken: @unchecked Sendable {
    private let lock = NSLock()
    private var _isCancelled = false

    public init() {}

    public var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _isCancelled
    }

    public func cancel() {
        lock.lock()
        _isCancelled = true
        lock.unlock()
    }
}

private final class ProgressBridge: @unchecked Sendable {
    let token: TransferCancellationToken?
    let onProgress: @Sendable (UInt64, UInt64) -> Void

    init(token: TransferCancellationToken?, onProgress: @escaping @Sendable (UInt64, UInt64) -> Void) {
        self.token = token
        self.onProgress = onProgress
    }
}

private func mtpProgressCallback(sent: UInt64, total: UInt64, data: UnsafeRawPointer?) -> Int32 {
    guard let data else { return 0 }
    let bridge = Unmanaged<ProgressBridge>.fromOpaque(data).takeUnretainedValue()
    bridge.onProgress(sent, total)
    if bridge.token?.isCancelled == true {
        return 1
    }
    return 0
}

/// Thread-safe asynchronous wrapper around libmtp.
/// All blocking USB/MTP calls are serialized on a dedicated background DispatchQueue.
public final class MTPClient: @unchecked Sendable {
    private let queue = DispatchQueue(label: "dev.stokeusb.mtp-serial", qos: .userInitiated)
    private var activeDevice: UnsafeMutablePointer<LIBMTP_mtpdevice_t>?
    private var activeDescriptor: MTPDeviceDescriptor?
    private static let initOnce: Void = {
        LIBMTP_Init()
    }()

    public init() {
        _ = Self.initOnce
    }

    deinit {
        queue.sync {
            releaseDeviceLocked()
        }
    }

    public func detectDevices() async throws -> [MTPDeviceDescriptor] {
        try await runOnQueue {
            var rawDevices: UnsafeMutablePointer<LIBMTP_raw_device_t>?
            var count: Int32 = 0
            let status = LIBMTP_Detect_Raw_Devices(&rawDevices, &count)

            defer {
                if let rawDevices {
                    free(rawDevices)
                }
            }

            if status == LIBMTP_ERROR_NO_DEVICE_ATTACHED || count <= 0 {
                return []
            }

            guard status == LIBMTP_ERROR_NONE, let rawDevices else {
                throw MTPError.operationFailed("USB scan failed (code \(status.rawValue))")
            }

            var results: [MTPDeviceDescriptor] = []
            for i in 0..<Int(count) {
                let raw = rawDevices[i]
                let vendor = raw.device_entry.vendor.map { String(cString: $0) } ?? ""
                let product = raw.device_entry.product.map { String(cString: $0) } ?? ""
                results.append(
                    MTPDeviceDescriptor(
                        busLocation: raw.bus_location,
                        deviceNumber: raw.devnum,
                        vendorID: raw.device_entry.vendor_id,
                        productID: raw.device_entry.product_id,
                        vendorName: vendor,
                        productName: product
                    )
                )
            }

            // Show Amazon Kindle devices first.
            return results.sorted { lhs, rhs in
                if lhs.isKindle != rhs.isKindle {
                    return lhs.isKindle && !rhs.isKindle
                }
                return lhs.productName.localizedStandardCompare(rhs.productName) == .orderedAscending
            }
        }
    }

    public func connect(to descriptor: MTPDeviceDescriptor) async throws -> MTPConnectedDevice {
        try await runOnQueue {
            self.releaseDeviceLocked()

            var rawDevices: UnsafeMutablePointer<LIBMTP_raw_device_t>?
            var count: Int32 = 0
            let status = LIBMTP_Detect_Raw_Devices(&rawDevices, &count)

            defer {
                if let rawDevices {
                    free(rawDevices)
                }
            }

            guard status == LIBMTP_ERROR_NONE, let rawDevices, count > 0 else {
                throw MTPError.noDevicesFound
            }

            var matchedIndex: Int?
            for i in 0..<Int(count) {
                let raw = rawDevices[i]
                if raw.bus_location == descriptor.busLocation &&
                    raw.devnum == descriptor.deviceNumber &&
                    raw.device_entry.vendor_id == descriptor.vendorID &&
                    raw.device_entry.product_id == descriptor.productID {
                    matchedIndex = i
                    break
                }
            }

            guard let index = matchedIndex else {
                throw MTPError.noDevicesFound
            }

            var rawCopy = rawDevices[index]
            guard let device = LIBMTP_Open_Raw_Device_Uncached(&rawCopy) else {
                throw MTPError.deviceBusy("LIBMTP_Open_Raw_Device_Uncached returned nil")
            }

            self.activeDevice = device
            self.activeDescriptor = descriptor

            return self.buildConnectedDeviceLocked(device: device, descriptor: descriptor)
        }
    }

    public func disconnect() async {
        await withCheckedContinuation { continuation in
            queue.async {
                self.releaseDeviceLocked()
                continuation.resume()
            }
        }
    }

    public func refreshDeviceInfo() async throws -> MTPConnectedDevice {
        try await runOnQueue {
            guard let device = self.activeDevice, let descriptor = self.activeDescriptor else {
                throw MTPError.deviceNotConnected
            }
            return self.buildConnectedDeviceLocked(device: device, descriptor: descriptor)
        }
    }

    public func listChildren(storageID: UInt32, parentID: UInt32) async throws -> [MTPFileItem] {
        try await runOnQueue {
            guard let device = self.activeDevice else {
                throw MTPError.deviceNotConnected
            }
            LIBMTP_Clear_Errorstack(device)

            var current = LIBMTP_Get_Files_And_Folders(device, storageID, parentID)
            var items: [MTPFileItem] = []

            while let filePtr = current {
                let next = filePtr.pointee.next
                let name = filePtr.pointee.filename.map { String(cString: $0) } ?? "(Unnamed)"
                let modTime = filePtr.pointee.modificationdate
                let modifiedAt: Date? = modTime > 0 ? Date(timeIntervalSince1970: TimeInterval(modTime)) : nil
                let isFolder = filePtr.pointee.filetype == LIBMTP_FILETYPE_FOLDER

                items.append(
                    MTPFileItem(
                        id: filePtr.pointee.item_id,
                        parentID: filePtr.pointee.parent_id,
                        storageID: filePtr.pointee.storage_id,
                        name: name,
                        size: filePtr.pointee.filesize,
                        modifiedAt: modifiedAt,
                        isFolder: isFolder
                    )
                )

                LIBMTP_destroy_file_t(filePtr)
                current = next
            }

            if items.isEmpty, let errorMessage = self.consumeErrorStackLocked(device: device) {
                throw MTPError.operationFailed(errorMessage)
            }

            return items
        }
    }

    public func createFolder(name: String, storageID: UInt32, parentID: UInt32) async throws -> UInt32 {
        guard let cleanName = StorageFormatting.sanitizedFilename(name) else {
            throw MTPError.invalidName(name)
        }

        return try await runOnQueue {
            guard let device = self.activeDevice else {
                throw MTPError.deviceNotConnected
            }
            LIBMTP_Clear_Errorstack(device)

            guard let cName = strdup(cleanName) else {
                throw MTPError.operationFailed("Out of memory")
            }
            defer { free(cName) }

            let folderID = LIBMTP_Create_Folder(device, cName, parentID, storageID)
            if folderID == 0 {
                let detail = self.consumeErrorStackLocked(device: device) ?? "Could not create folder."
                throw MTPError.operationFailed(detail)
            }
            return folderID
        }
    }

    public func renameItem(id: UInt32, newName: String) async throws {
        guard let cleanName = StorageFormatting.sanitizedFilename(newName) else {
            throw MTPError.invalidName(newName)
        }

        try await runOnQueue {
            guard let device = self.activeDevice else {
                throw MTPError.deviceNotConnected
            }
            LIBMTP_Clear_Errorstack(device)

            guard let cName = strdup(cleanName) else {
                throw MTPError.operationFailed("Out of memory")
            }
            defer { free(cName) }

            let result = LIBMTP_Set_Object_Filename(device, id, cName)
            if result != 0 {
                let detail = self.consumeErrorStackLocked(device: device) ?? "Could not rename item."
                throw MTPError.operationFailed(detail)
            }
        }
    }

    public func deleteItem(id: UInt32) async throws {
        try await runOnQueue {
            guard let device = self.activeDevice else {
                throw MTPError.deviceNotConnected
            }
            LIBMTP_Clear_Errorstack(device)

            let result = LIBMTP_Delete_Object(device, id)
            if result != 0 {
                let detail = self.consumeErrorStackLocked(device: device) ?? "Could not delete item."
                throw MTPError.operationFailed(detail)
            }
        }
    }

    public func uploadFile(
        localURL: URL,
        storageID: UInt32,
        parentID: UInt32,
        cancellationToken: TransferCancellationToken? = nil,
        onProgress: @escaping @Sendable (UInt64, UInt64) -> Void = { _, _ in }
    ) async throws -> UInt32 {
        let attributes: [FileAttributeKey: Any]
        do {
            attributes = try FileManager.default.attributesOfItem(atPath: localURL.path)
        } catch {
            throw MTPError.fileNotFound(localURL.path)
        }
        let fileSize = (attributes[.size] as? NSNumber)?.uint64Value ?? 0
        let filename = localURL.lastPathComponent

        return try await runOnQueue {
            guard let device = self.activeDevice else {
                throw MTPError.deviceNotConnected
            }
            if cancellationToken?.isCancelled == true {
                throw MTPError.cancelled
            }
            LIBMTP_Clear_Errorstack(device)

            guard let fileMeta = LIBMTP_new_file_t() else {
                throw MTPError.operationFailed("Could not allocate MTP file metadata.")
            }
            defer { LIBMTP_destroy_file_t(fileMeta) }

            fileMeta.pointee.filename = strdup(filename)
            fileMeta.pointee.filesize = fileSize
            fileMeta.pointee.parent_id = parentID
            fileMeta.pointee.storage_id = storageID
            fileMeta.pointee.filetype = Self.mtpFileType(for: localURL.pathExtension)

            let bridge = ProgressBridge(token: cancellationToken, onProgress: onProgress)
            let bridgePtr = Unmanaged.passUnretained(bridge).toOpaque()

            let result = localURL.path.withCString { cPath in
                LIBMTP_Send_File_From_File(device, cPath, fileMeta, mtpProgressCallback, bridgePtr)
            }

            if cancellationToken?.isCancelled == true {
                throw MTPError.cancelled
            }
            if result != 0 {
                let detail = self.consumeErrorStackLocked(device: device) ?? "Upload failed for \(filename)."
                throw MTPError.operationFailed(detail)
            }
            return fileMeta.pointee.item_id
        }
    }

    public func downloadFile(
        itemID: UInt32,
        destinationURL: URL,
        cancellationToken: TransferCancellationToken? = nil,
        onProgress: @escaping @Sendable (UInt64, UInt64) -> Void = { _, _ in }
    ) async throws {
        try await runOnQueue {
            guard let device = self.activeDevice else {
                throw MTPError.deviceNotConnected
            }
            if cancellationToken?.isCancelled == true {
                throw MTPError.cancelled
            }
            LIBMTP_Clear_Errorstack(device)

            let bridge = ProgressBridge(token: cancellationToken, onProgress: onProgress)
            let bridgePtr = Unmanaged.passUnretained(bridge).toOpaque()

            let result = destinationURL.path.withCString { cPath in
                LIBMTP_Get_File_To_File(device, itemID, cPath, mtpProgressCallback, bridgePtr)
            }

            if cancellationToken?.isCancelled == true {
                try? FileManager.default.removeItem(at: destinationURL)
                throw MTPError.cancelled
            }
            if result != 0 {
                try? FileManager.default.removeItem(at: destinationURL)
                let detail = self.consumeErrorStackLocked(device: device) ?? "Download failed."
                throw MTPError.operationFailed(detail)
            }
        }
    }

    // MARK: - Private helpers

    private func runOnQueue<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    continuation.resume(returning: try work())
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func releaseDeviceLocked() {
        if let device = activeDevice {
            LIBMTP_Release_Device(device)
            activeDevice = nil
        }
        activeDescriptor = nil
    }

    private func buildConnectedDeviceLocked(
        device: UnsafeMutablePointer<LIBMTP_mtpdevice_t>,
        descriptor: MTPDeviceDescriptor
    ) -> MTPConnectedDevice {
        let friendlyName = takeOwnedCString(LIBMTP_Get_Friendlyname(device)) ?? ""
        let modelName = takeOwnedCString(LIBMTP_Get_Modelname(device)) ?? ""
        let manufacturer = takeOwnedCString(LIBMTP_Get_Manufacturername(device)) ?? ""
        let serialNumber = takeOwnedCString(LIBMTP_Get_Serialnumber(device)) ?? ""

        LIBMTP_Get_Storage(device, LIBMTP_STORAGE_SORTBY_NOTSORTED)
        var storages: [MTPStorageInfo] = []
        var storagePtr = device.pointee.storage
        while let current = storagePtr {
            let desc = current.pointee.StorageDescription.map { String(cString: $0) } ?? "Internal Storage"
            storages.append(
                MTPStorageInfo(
                    id: current.pointee.id,
                    description: desc.isEmpty ? "Internal Storage" : desc,
                    maxCapacity: current.pointee.MaxCapacity,
                    freeSpace: current.pointee.FreeSpaceInBytes
                )
            )
            storagePtr = current.pointee.next
        }

        return MTPConnectedDevice(
            descriptor: descriptor,
            friendlyName: friendlyName,
            modelName: modelName,
            manufacturer: manufacturer,
            serialNumber: serialNumber,
            storages: storages
        )
    }

    private func takeOwnedCString(_ ptr: UnsafeMutablePointer<CChar>?) -> String? {
        guard let ptr else { return nil }
        defer { free(ptr) }
        return String(cString: ptr).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func consumeErrorStackLocked(device: UnsafeMutablePointer<LIBMTP_mtpdevice_t>) -> String? {
        var messages: [String] = []
        var err = LIBMTP_Get_Errorstack(device)
        while let current = err {
            if let text = current.pointee.error_text {
                messages.append(String(cString: text))
            }
            err = current.pointee.next
        }
        LIBMTP_Clear_Errorstack(device)
        return messages.isEmpty ? nil : messages.joined(separator: "; ")
    }

    private static func mtpFileType(for pathExtension: String) -> LIBMTP_filetype_t {
        switch pathExtension.lowercased() {
        case "txt", "md", "csv":
            return LIBMTP_FILETYPE_TEXT
        case "html", "htm":
            return LIBMTP_FILETYPE_HTML
        case "jpg", "jpeg":
            return LIBMTP_FILETYPE_JPEG
        case "png":
            return LIBMTP_FILETYPE_PNG
        case "gif":
            return LIBMTP_FILETYPE_GIF
        case "mp3":
            return LIBMTP_FILETYPE_MP3
        case "m4a", "aac":
            return LIBMTP_FILETYPE_AAC
        case "wav":
            return LIBMTP_FILETYPE_WAV
        case "xml":
            return LIBMTP_FILETYPE_XML
        default:
            return LIBMTP_FILETYPE_UNKNOWN
        }
    }
}
