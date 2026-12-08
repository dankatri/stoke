import Foundation

public enum MTPError: LocalizedError, Equatable, Sendable {
    case noDevicesFound
    case deviceNotConnected
    case deviceBusy(String)
    case openFailed(String)
    case operationFailed(String)
    case invalidName(String)
    case fileNotFound(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .noDevicesFound:
            return "No Kindle or MTP device detected."
        case .deviceNotConnected:
            return "No device is currently connected."
        case .deviceBusy(let detail):
            return "The Kindle USB interface is busy. Close Image Capture, Photos, or Send to Kindle and try again. (\(detail))"
        case .openFailed(let detail):
            return "Could not open the device: \(detail)"
        case .operationFailed(let detail):
            return "MTP operation failed: \(detail)"
        case .invalidName(let name):
            return "Invalid file or folder name: “\(name)”."
        case .fileNotFound(let path):
            return "Local file not found: \(path)"
        case .cancelled:
            return "Transfer was cancelled."
        }
    }
}
