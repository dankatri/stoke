import Foundation

public enum StorageFormatting {
    public static func formatBytes(_ bytes: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(min(bytes, UInt64(Int64.max))), countStyle: .file)
    }

    public static func shouldSkipLocalFile(named name: String) -> Bool {
        name == ".DS_Store" || name.hasPrefix("._") || name == ".Spotlight-V100" || name == ".Trashes"
    }

    public static func sanitizedFilename(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed != ".",
              trimmed != "..",
              !trimmed.contains("/"),
              !trimmed.contains("\0")
        else {
            return nil
        }
        return trimmed
    }

    public static func availableURL(for name: String, in directory: URL, reserved: Set<String> = []) -> URL {
        let safeName = sanitizedFilename(name.replacingOccurrences(of: "/", with: "-")) ?? "Untitled"
        let stem = (safeName as NSString).deletingPathExtension
        let ext = (safeName as NSString).pathExtension

        var candidate = safeName
        var number = 2
        while reserved.contains(candidate.lowercased())
            || FileManager.default.fileExists(atPath: directory.appendingPathComponent(candidate).path) {
            candidate = ext.isEmpty ? "\(stem) \(number)" : "\(stem) \(number).\(ext)"
            number += 1
        }
        return directory.appendingPathComponent(candidate)
    }

    public static func sortItems(
        _ items: [MTPFileItem],
        by order: FileSortOrder,
        ascending: Bool
    ) -> [MTPFileItem] {
        items.sorted { lhs, rhs in
            if lhs.isFolder != rhs.isFolder {
                return lhs.isFolder && !rhs.isFolder
            }
            let comparison: ComparisonResult
            switch order {
            case .name:
                comparison = lhs.name.localizedStandardCompare(rhs.name)
            case .size:
                if lhs.size == rhs.size {
                    comparison = lhs.name.localizedStandardCompare(rhs.name)
                } else {
                    comparison = lhs.size < rhs.size ? .orderedAscending : .orderedDescending
                }
            case .dateModified:
                let lDate = lhs.modifiedAt ?? .distantPast
                let rDate = rhs.modifiedAt ?? .distantPast
                if lDate == rDate {
                    comparison = lhs.name.localizedStandardCompare(rhs.name)
                } else {
                    comparison = lDate < rDate ? .orderedAscending : .orderedDescending
                }
            }
            return ascending ? (comparison == .orderedAscending) : (comparison == .orderedDescending)
        }
    }
}

public enum FileSortOrder: String, CaseIterable, Sendable {
    case name
    case size
    case dateModified
}
