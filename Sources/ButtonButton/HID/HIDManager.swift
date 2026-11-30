import Foundation
import IOKit
import IOKit.hid
import Synchronization

/// Watches for VIA raw-HID interfaces on a dedicated run-loop thread.
final class HIDManager: @unchecked Sendable {
    /// Called on the main queue with the current list of devices.
    var onDevicesChanged: (@MainActor ([HIDDeviceHandle]) -> Void)?
    /// Called on the main queue if macOS refuses access.
    var onError: (@MainActor (String) -> Void)?

    private var manager: IOHIDManager?
    private var thread: Thread?
    private let handles = Mutex<[UInt64: HIDDeviceHandle]>([:])

    func start() {
        guard thread == nil else { return }
        let newThread = Thread { [weak self] in self?.runLoopThread() }
        newThread.name = "ButtonButton HID"
        thread = newThread
        newThread.start()
    }

    private func runLoopThread() {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        self.manager = manager

        let matching: [String: Any] = [
            kIOHIDDeviceUsagePageKey: 0xFF60,
            kIOHIDDeviceUsageKey: 0x61,
        ]
        IOHIDManagerSetDeviceMatching(manager, matching as CFDictionary)

        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(
            manager,
            { context, _, _, device in
                guard let context else { return }
                Unmanaged<HIDManager>.fromOpaque(context).takeUnretainedValue().deviceAdded(device)
            }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(
            manager,
            { context, _, _, device in
                guard let context else { return }
                Unmanaged<HIDManager>.fromOpaque(context).takeUnretainedValue().deviceRemoved(device)
            }, context)

        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        let status = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        if status != kIOReturnSuccess {
            Log.hid.error("IOHIDManagerOpen failed: \(String(format: "0x%08X", status), privacy: .public)")
            let message = String(
                format:
                    "macOS didn't allow access to HID devices (0x%08X). Open System Settings → Privacy & Security → Input Monitoring, allow ButtonButton (or Terminal, if you started it with swift run), then relaunch.",
                status)
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated { self?.onError?(message) }
            }
        }
        CFRunLoopRun()
    }

    private func deviceAdded(_ device: IOHIDDevice) {
        let info = HIDManager.info(for: device)
        Log.hid.info("VIA interface added: \(info.displayName, privacy: .public) (\(info.vidPid, privacy: .public))")
        let handle = HIDDeviceHandle(device: device, info: info)
        IOHIDDeviceRegisterInputReportCallback(
            device,
            handle.buffer,
            handle.bufferSize,
            { context, _, _, _, _, report, length in
                guard let context else { return }
                let handle = Unmanaged<HIDDeviceHandle>.fromOpaque(context).takeUnretainedValue()
                let bytes = Array(UnsafeBufferPointer(start: UnsafePointer(report), count: max(0, length)))
                handle.receive(bytes)
            },
            Unmanaged.passUnretained(handle).toOpaque()
        )
        let list = handles.withLock { handles in
            handles[info.id] = handle
            return Array(handles.values)
        }
        publish(list)
    }

    private func deviceRemoved(_ device: IOHIDDevice) {
        let info = HIDManager.info(for: device)
        let id = info.id
        Log.hid.info("VIA interface removed: \(info.displayName, privacy: .public) (\(info.vidPid, privacy: .public))")
        let (removed, list) = handles.withLock { handles in
            (handles.removeValue(forKey: id), Array(handles.values))
        }
        if let removed {
            IOHIDDeviceRegisterInputReportCallback(removed.device, removed.buffer, removed.bufferSize, nil, nil)
        }
        publish(list)
    }

    private func publish(_ list: [HIDDeviceHandle]) {
        let sorted = list.sorted { $0.info.displayName < $1.info.displayName }
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.onDevicesChanged?(sorted) }
        }
    }

    static func info(for device: IOHIDDevice) -> HIDDeviceInfo {
        func property(_ key: String) -> Any? {
            IOHIDDeviceGetProperty(device, key as CFString)
        }
        let name = property(kIOHIDProductKey) as? String ?? "Unknown keyboard"
        let manufacturer = property(kIOHIDManufacturerKey) as? String ?? ""
        let vendorID = (property(kIOHIDVendorIDKey) as? NSNumber)?.intValue ?? 0
        let productID = (property(kIOHIDProductIDKey) as? NSNumber)?.intValue ?? 0

        var entryID: UInt64 = 0
        IORegistryEntryGetRegistryEntryID(IOHIDDeviceGetService(device), &entryID)
        if entryID == 0 {
            entryID = UInt64(UInt(bitPattern: Unmanaged.passUnretained(device).toOpaque()))
        }
        return HIDDeviceInfo(id: entryID, name: name, manufacturer: manufacturer, vendorID: vendorID, productID: productID)
    }
}
