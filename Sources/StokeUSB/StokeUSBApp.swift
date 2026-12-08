import AppKit
import KindleMTP
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if let outDir = ProcessInfo.processInfo.environment["STOKE_CAPTURE_SCREENSHOTS"] {
            Task { @MainActor in
                ScreenshotRenderer.renderAll(to: URL(fileURLWithPath: outDir))
                NSApp.terminate(nil)
            }
            return
        }
        #endif
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

#if DEBUG
@MainActor
private enum ScreenshotRenderer {
    static func renderAll(to directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        // 1. Disconnected / Onboarding state
        let disconnectedVM = AppViewModel(autoStart: false)
        render(view: ContentView(viewModel: disconnectedVM), to: directory.appendingPathComponent("disconnected.png"))

        // 2. Connected Kindle Paperwhite browsing documents/
        let connectedVM = AppViewModel(autoStart: false)
        let desc = MTPDeviceDescriptor(
            busLocation: 1,
            deviceNumber: 2,
            vendorID: 0x1949,
            productID: 0x9981,
            vendorName: "Amazon",
            productName: "Kindle Paperwhite"
        )
        let storage = MTPStorageInfo(
            id: 1,
            description: "Internal Storage",
            maxCapacity: 13_421_772_800,
            freeSpace: 9_851_624_184
        )
        connectedVM.availableDevices = [desc]
        connectedVM.connectedDevice = MTPConnectedDevice(
            descriptor: desc,
            friendlyName: "Kindle Paperwhite",
            modelName: "Kindle Paperwhite (12th Gen)",
            manufacturer: "Amazon",
            serialNumber: "G001XX000000",
            storages: [storage]
        )
        connectedVM.selectedStorageID = 1
        connectedVM.documentsFolderID = 10
        connectedVM.breadcrumbs = [
            MTPBreadcrumb(id: MTPFileItem.rootFolderID, name: "Kindle Paperwhite"),
            MTPBreadcrumb(id: 10, name: "documents")
        ]
        let now = Date()
        connectedVM.items = [
            MTPFileItem(id: 101, parentID: 10, storageID: 1, name: "Sci-Fi", size: 0, modifiedAt: now.addingTimeInterval(-86400 * 14), isFolder: true),
            MTPFileItem(id: 102, parentID: 10, storageID: 1, name: "Dictionaries", size: 0, modifiedAt: now.addingTimeInterval(-86400 * 60), isFolder: true),
            MTPFileItem(id: 201, parentID: 10, storageID: 1, name: "Dune - Frank Herbert.epub", size: 2_480_120, modifiedAt: now.addingTimeInterval(-86400 * 2), isFolder: false),
            MTPFileItem(id: 202, parentID: 10, storageID: 1, name: "Project Hail Mary.kfx", size: 4_120_890, modifiedAt: now.addingTimeInterval(-86400 * 5), isFolder: false),
            MTPFileItem(id: 203, parentID: 10, storageID: 1, name: "The Left Hand of Darkness.azw3", size: 1_845_300, modifiedAt: now.addingTimeInterval(-86400 * 9), isFolder: false),
            MTPFileItem(id: 204, parentID: 10, storageID: 1, name: "Designing Data-Intensive Applications.pdf", size: 18_940_210, modifiedAt: now.addingTimeInterval(-86400 * 12), isFolder: false),
            MTPFileItem(id: 205, parentID: 10, storageID: 1, name: "My Clippings.txt", size: 48_320, modifiedAt: now.addingTimeInterval(-3600 * 4), isFolder: false)
        ]
        connectedVM.statusMessage = "Connected to Kindle Paperwhite"
        render(view: ContentView(viewModel: connectedVM), to: directory.appendingPathComponent("browser.png"))
    }

    private static func render<V: View>(view: V, to url: URL) {
        let size = NSSize(width: 960, height: 620)
        let hosting = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        hosting.frame = NSRect(origin: .zero, size: size)

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Stoke USB"
        window.appearance = NSAppearance(named: .aqua)
        window.backgroundColor = .windowBackgroundColor
        window.contentView = hosting
        window.layoutIfNeeded()
        hosting.layoutSubtreeIfNeeded()

        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: url)
        }
    }
}
#endif

@main
struct StokeUSBApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var viewModel = AppViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView(viewModel: viewModel)
                .frame(minWidth: 780, minHeight: 500)
        }
        .defaultSize(width: 980, height: 640)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Upload Files…") {
                    viewModel.presentUploadPanel()
                }
                .keyboardShortcut("u", modifiers: .command)
                .disabled(!viewModel.canMutateFiles)

                Button("New Folder…") {
                    viewModel.isShowingNewFolderSheet = true
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(!viewModel.canMutateFiles)
            }

            CommandGroup(after: .toolbar) {
                Button("Refresh") {
                    Task { await viewModel.refreshCurrentFolder() }
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(viewModel.connectedDevice == nil || viewModel.isTransferring)

                Button("Scan for Devices") {
                    Task { await viewModel.scanAndAutoConnect() }
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(viewModel.isTransferring)
            }
        }
    }
}
