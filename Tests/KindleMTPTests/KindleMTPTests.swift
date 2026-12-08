import Foundation
import KindleMTP
import Testing

@Suite("KindleMTP Utilities & Models")
struct KindleMTPTests {
    @Test("Amazon vendor ID identifies Kindle devices")
    func kindleVendorDetection() {
        let kindle = MTPDeviceDescriptor(
            busLocation: 1,
            deviceNumber: 2,
            vendorID: 0x1949,
            productID: 0x0324,
            vendorName: "Amazon",
            productName: "Kindle Paperwhite"
        )
        let other = MTPDeviceDescriptor(
            busLocation: 1,
            deviceNumber: 3,
            vendorID: 0x18D1,
            productID: 0x4EE1,
            vendorName: "Google",
            productName: "Pixel"
        )
        #expect(kindle.isKindle)
        #expect(!other.isKindle)
    }

    @Test("Filename sanitization rejects empty, slash, and traversal names")
    func filenameSanitization() {
        #expect(StorageFormatting.sanitizedFilename("  My Books  ") == "My Books")
        #expect(StorageFormatting.sanitizedFilename("") == nil)
        #expect(StorageFormatting.sanitizedFilename("   ") == nil)
        #expect(StorageFormatting.sanitizedFilename(".") == nil)
        #expect(StorageFormatting.sanitizedFilename("..") == nil)
        #expect(StorageFormatting.sanitizedFilename("a/b") == nil)
    }

    @Test("macOS metadata files are skipped on upload")
    func skipMetadataFiles() {
        #expect(StorageFormatting.shouldSkipLocalFile(named: ".DS_Store"))
        #expect(StorageFormatting.shouldSkipLocalFile(named: "._book.epub"))
        #expect(!StorageFormatting.shouldSkipLocalFile(named: "Dune.epub"))
    }

    @Test("Sorting keeps folders above files")
    func sortFoldersFirst() {
        let items = [
            MTPFileItem(id: 1, parentID: 0, storageID: 1, name: "Alpha.epub", size: 100, modifiedAt: nil, isFolder: false),
            MTPFileItem(id: 2, parentID: 0, storageID: 1, name: "Zebra", size: 0, modifiedAt: nil, isFolder: true),
            MTPFileItem(id: 3, parentID: 0, storageID: 1, name: "Books", size: 0, modifiedAt: nil, isFolder: true),
            MTPFileItem(id: 4, parentID: 0, storageID: 1, name: "Beta.pdf", size: 500, modifiedAt: nil, isFolder: false)
        ]

        let sorted = StorageFormatting.sortItems(items, by: .name, ascending: true)
        #expect(sorted.map(\.name) == ["Books", "Zebra", "Alpha.epub", "Beta.pdf"])

        let sortedBySizeDesc = StorageFormatting.sortItems(items, by: .size, ascending: false)
        #expect(sortedBySizeDesc.map(\.name) == ["Zebra", "Books", "Beta.pdf", "Alpha.epub"])
    }

    @Test("Storage space fraction clamps cleanly")
    func storageFraction() {
        let storage = MTPStorageInfo(id: 1, description: "Internal", maxCapacity: 1000, freeSpace: 250)
        #expect(storage.usedSpace == 750)
        #expect(abs(storage.usedFraction - 0.75) < 0.0001)

        let empty = MTPStorageInfo(id: 2, description: "Empty", maxCapacity: 0, freeSpace: 0)
        #expect(empty.usedFraction == 0)
    }
}
