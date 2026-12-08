import Foundation

public struct MTPDeviceDescriptor: Identifiable, Hashable, Sendable {
    public static let amazonVendorID: UInt16 = 0x1949

    public let busLocation: UInt32
    public let deviceNumber: UInt8
    public let vendorID: UInt16
    public let productID: UInt16
    public let vendorName: String
    public let productName: String

    public var id: String {
        "\(busLocation):\(deviceNumber):\(vendorID):\(productID)"
    }

    public var isKindle: Bool {
        vendorID == Self.amazonVendorID
    }

    public init(
        busLocation: UInt32,
        deviceNumber: UInt8,
        vendorID: UInt16,
        productID: UInt16,
        vendorName: String,
        productName: String
    ) {
        self.busLocation = busLocation
        self.deviceNumber = deviceNumber
        self.vendorID = vendorID
        self.productID = productID
        self.vendorName = vendorName
        self.productName = productName
    }
}

public struct MTPStorageInfo: Identifiable, Hashable, Sendable {
    public let id: UInt32
    public let description: String
    public let maxCapacity: UInt64
    public let freeSpace: UInt64

    public var usedSpace: UInt64 {
        maxCapacity >= freeSpace ? maxCapacity - freeSpace : 0
    }

    public var usedFraction: Double {
        guard maxCapacity > 0 else { return 0 }
        return min(max(Double(usedSpace) / Double(maxCapacity), 0), 1)
    }

    public init(id: UInt32, description: String, maxCapacity: UInt64, freeSpace: UInt64) {
        self.id = id
        self.description = description
        self.maxCapacity = maxCapacity
        self.freeSpace = freeSpace
    }
}

public struct MTPConnectedDevice: Identifiable, Hashable, Sendable {
    public let descriptor: MTPDeviceDescriptor
    public let friendlyName: String
    public let modelName: String
    public let manufacturer: String
    public let serialNumber: String
    public let storages: [MTPStorageInfo]

    public var id: String { descriptor.id }

    public var displayName: String {
        if !friendlyName.isEmpty { return friendlyName }
        if !modelName.isEmpty { return modelName }
        if !descriptor.productName.isEmpty { return descriptor.productName }
        return descriptor.isKindle ? "Kindle" : "MTP Device"
    }

    public var primaryStorage: MTPStorageInfo? {
        storages.first
    }

    public var totalCapacity: UInt64 {
        storages.reduce(0) { $0 + $1.maxCapacity }
    }

    public var totalFreeSpace: UInt64 {
        storages.reduce(0) { $0 + $1.freeSpace }
    }

    public var totalUsedSpace: UInt64 {
        totalCapacity >= totalFreeSpace ? totalCapacity - totalFreeSpace : 0
    }

    public var usedFraction: Double {
        guard totalCapacity > 0 else { return 0 }
        return min(max(Double(totalUsedSpace) / Double(totalCapacity), 0), 1)
    }

    public init(
        descriptor: MTPDeviceDescriptor,
        friendlyName: String,
        modelName: String,
        manufacturer: String,
        serialNumber: String,
        storages: [MTPStorageInfo]
    ) {
        self.descriptor = descriptor
        self.friendlyName = friendlyName
        self.modelName = modelName
        self.manufacturer = manufacturer
        self.serialNumber = serialNumber
        self.storages = storages
    }
}

public struct MTPFileItem: Identifiable, Hashable, Sendable {
    public static let rootFolderID: UInt32 = 0xFFFFFFFF

    public let id: UInt32
    public let parentID: UInt32
    public let storageID: UInt32
    public let name: String
    public let size: UInt64
    public let modifiedAt: Date?
    public let isFolder: Bool

    public var fileExtension: String {
        guard !isFolder else { return "" }
        return URL(fileURLWithPath: name).pathExtension.lowercased()
    }

    public init(
        id: UInt32,
        parentID: UInt32,
        storageID: UInt32,
        name: String,
        size: UInt64,
        modifiedAt: Date?,
        isFolder: Bool
    ) {
        self.id = id
        self.parentID = parentID
        self.storageID = storageID
        self.name = name
        self.size = size
        self.modifiedAt = modifiedAt
        self.isFolder = isFolder
    }
}

public struct MTPBreadcrumb: Identifiable, Hashable, Sendable {
    public let id: UInt32
    public let name: String

    public init(id: UInt32, name: String) {
        self.id = id
        self.name = name
    }
}

public struct TransferProgress: Sendable {
    public let itemName: String
    public let bytesTransferred: UInt64
    public let totalBytes: UInt64
    public let completedItems: Int
    public let totalItems: Int

    public var fraction: Double {
        guard totalBytes > 0 else {
            return totalItems > 0 ? Double(completedItems) / Double(totalItems) : 0
        }
        return min(max(Double(bytesTransferred) / Double(totalBytes), 0), 1)
    }

    public init(
        itemName: String,
        bytesTransferred: UInt64,
        totalBytes: UInt64,
        completedItems: Int = 0,
        totalItems: Int = 1
    ) {
        self.itemName = itemName
        self.bytesTransferred = bytesTransferred
        self.totalBytes = totalBytes
        self.completedItems = completedItems
        self.totalItems = totalItems
    }
}
