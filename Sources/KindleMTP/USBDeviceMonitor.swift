import Foundation
import IOKit
import IOKit.usb

/// Watches macOS USB attach/detach events via IOKit and invokes a debounced callback.
public final class USBDeviceMonitor: @unchecked Sendable {
    private let queue = DispatchQueue(label: "dev.stokeusb.usb-monitor")
    private var notificationPort: IONotificationPortRef?
    private var addedIterator: io_iterator_t = 0
    private var removedIterator: io_iterator_t = 0
    private var debounceWorkItem: DispatchWorkItem?
    private var onChange: (@Sendable () -> Void)?
    private var isStarted = false

    public init() {}

    deinit {
        stop()
    }

    public func start(onChange: @escaping @Sendable () -> Void) {
        queue.sync {
            guard !isStarted else { return }
            self.onChange = onChange

            guard let port = IONotificationPortCreate(kIOMainPortDefault) else {
                return
            }
            IONotificationPortSetDispatchQueue(port, queue)
            self.notificationPort = port

            let selfPtr = Unmanaged.passUnretained(self).toOpaque()

            if let matchAdded = IOServiceMatching(kIOUSBDeviceClassName) {
                let status = IOServiceAddMatchingNotification(
                    port,
                    kIOFirstMatchNotification,
                    matchAdded,
                    usbNotificationCallback,
                    selfPtr,
                    &addedIterator
                )
                if status == KERN_SUCCESS {
                    drainIterator(addedIterator)
                }
            }

            if let matchRemoved = IOServiceMatching(kIOUSBDeviceClassName) {
                let status = IOServiceAddMatchingNotification(
                    port,
                    kIOTerminatedNotification,
                    matchRemoved,
                    usbNotificationCallback,
                    selfPtr,
                    &removedIterator
                )
                if status == KERN_SUCCESS {
                    drainIterator(removedIterator)
                }
            }

            isStarted = true
        }
    }

    public func stop() {
        queue.sync {
            debounceWorkItem?.cancel()
            debounceWorkItem = nil
            if addedIterator != 0 {
                IOObjectRelease(addedIterator)
                addedIterator = 0
            }
            if removedIterator != 0 {
                IOObjectRelease(removedIterator)
                removedIterator = 0
            }
            if let port = notificationPort {
                IONotificationPortDestroy(port)
                notificationPort = nil
            }
            onChange = nil
            isStarted = false
        }
    }

    fileprivate func handleNotification(iterator: io_iterator_t) {
        let count = drainIterator(iterator)
        guard count > 0 else { return }

        debounceWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.onChange?()
        }
        debounceWorkItem = work
        // Short debounce so the Kindle finishes enumerating its MTP interface before libmtp probes it.
        queue.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    @discardableResult
    private func drainIterator(_ iterator: io_iterator_t) -> Int {
        var count = 0
        while case let service = IOIteratorNext(iterator), service != 0 {
            IOObjectRelease(service)
            count += 1
        }
        return count
    }
}

private func usbNotificationCallback(refCon: UnsafeMutableRawPointer?, iterator: io_iterator_t) {
    guard let refCon else { return }
    let monitor = Unmanaged<USBDeviceMonitor>.fromOpaque(refCon).takeUnretainedValue()
    monitor.handleNotification(iterator: iterator)
}
