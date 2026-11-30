import Foundation
import IOKit.hid
import Synchronization

/// A VIA-capable HID interface (raw HID usage page 0xFF60, usage 0x61).
struct HIDDeviceInfo: Identifiable, Hashable {
    let id: UInt64
    let name: String
    let manufacturer: String
    let vendorID: Int
    let productID: Int

    var vidPid: String { String(format: "%04lX:%04lX", vendorID, productID) }

    var displayName: String {
        if manufacturer.isEmpty || name.hasPrefix(manufacturer) { return name }
        return "\(manufacturer) \(name)"
    }
}

enum HIDError: LocalizedError {
    case notConnected
    case writeFailed(IOReturn)
    case timeout
    case unhandled(UInt8)

    var errorDescription: String? {
        switch self {
        case .notConnected:
            return String(localized: "The keyboard is not connected.")
        case .writeFailed(let code):
            return String(
                format:
                    "Sending to the keyboard failed (IOReturn 0x%08X). Is it still plugged in? Wireless keyboards usually need a cable for configuration.",
                code)
        case .timeout:
            return
                "The keyboard didn't answer. Close other keyboard apps (VIA, Vial, or your keyboard maker's configurator), then try again."
        case .unhandled(let command):
            return String(format: String(localized: "This firmware doesn't support VIA command 0x%02X."), command)
        }
    }
}

/// One opened raw-HID interface. Requests are synchronous and must be made from a background queue.
final class HIDDeviceHandle: @unchecked Sendable {
    static let reportSize = 32

    let device: IOHIDDevice
    let info: HIDDeviceInfo
    let buffer: UnsafeMutablePointer<UInt8>
    /// Input report buffer; larger than a VIA report so oversized reports don't overflow it.
    static let inputBufferSize = 64
    var bufferSize: Int { Self.inputBufferSize }

    /// The request waiting for a reply (signalled when one arrives) and the latest reply.
    private struct Pending {
        var waiting: DispatchSemaphore?
        var response: [UInt8]?
    }

    private let pending = Mutex(Pending())

    init(device: IOHIDDevice, info: HIDDeviceInfo) {
        self.device = device
        self.info = info
        buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: Self.inputBufferSize)
        buffer.initialize(repeating: 0, count: Self.inputBufferSize)
    }

    deinit {
        buffer.deallocate()
    }

    /// Called on the HID thread whenever an input report arrives.
    func receive(_ bytes: [UInt8]) {
        var padded = bytes
        if padded.count < HIDDeviceHandle.reportSize {
            padded += [UInt8](repeating: 0, count: HIDDeviceHandle.reportSize - padded.count)
        }
        let semaphore = pending.withLock { state -> DispatchSemaphore? in
            if state.waiting != nil { state.response = padded }
            return state.waiting
        }
        semaphore?.signal()
    }

    /// Sends one 32-byte VIA packet and waits for the reply that echoes its first `echoLength` bytes.
    ///
    /// Matching more than the command byte stops a late reply to an earlier, timed-out read from being
    /// taken as the answer to a later read of a different offset.
    func transact(_ request: [UInt8], echoLength: Int, timeout: TimeInterval) throws -> [UInt8] {
        var packet = [UInt8](repeating: 0, count: HIDDeviceHandle.reportSize)
        for (index, byte) in request.prefix(HIDDeviceHandle.reportSize).enumerated() {
            packet[index] = byte
        }
        let command = packet[0]
        // Vial replies overwrite the packet from byte 0, so they are matched with an echo length of 0.
        let echo = min(max(echoLength, 0), request.count, HIDDeviceHandle.reportSize)
        let semaphore = DispatchSemaphore(value: 0)

        pending.withLock { $0 = Pending(waiting: semaphore, response: nil) }
        defer { pending.withLock { $0.waiting = nil } }

        let result: IOReturn = packet.withUnsafeBufferPointer { pointer in
            IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0, pointer.baseAddress!, pointer.count)
        }
        guard result == kIOReturnSuccess else {
            Log.hid.error(
                "Write of command \(String(format: "0x%02X", command), privacy: .public) failed: \(String(format: "0x%08X", result), privacy: .public)"
            )
            throw HIDError.writeFailed(result)
        }

        let deadline = DispatchTime.now() + timeout
        while true {
            if semaphore.wait(timeout: deadline) == .timedOut {
                Log.hid.error(
                    "No reply to command \(String(format: "0x%02X", command), privacy: .public) within \(timeout, privacy: .public)s")
                throw HIDError.timeout
            }
            let reply = pending.withLock { state -> [UInt8]? in
                defer { state.response = nil }
                return state.response
            }
            guard let reply else { continue }
            if echo == 0 || reply[..<echo].elementsEqual(packet[..<echo]) { return reply }
            if reply[0] == 0xFF { throw HIDError.unhandled(command) }
            // Anything else is an unrelated report; keep waiting for ours.
        }
    }
}
