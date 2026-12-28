import Foundation
import IOKit.hid
import VGNKit

/// Count only report categories, never log key values or pointer coordinates.
/// A standard mouse packet on its own is NOT proof of a DPI switch.
struct BluetoothActivity: Equatable {
    var motion = 0
    var buttons = 0
    var empty = 0
    var other = 0

    mutating func receive(id: UInt32, bytes: UnsafeBufferPointer<UInt8>) {
        guard id == 4, bytes.count == 7 || (bytes.count == 8 && bytes[0] == 4) else {
            other += 1
            return
        }
        let offset = bytes.count - 7
        if bytes[offset] != 0 || bytes[offset + 5] != 0 || bytes[offset + 6] != 0 {
            buttons += 1
        } else if bytes[(offset + 1)...(offset + 4)].contains(where: { $0 != 0 }) {
            motion += 1
        } else {
            empty += 1
        }
    }
}

/// A user-initiated, non-exclusive test scoped to one BLE mouse. All IOHID
/// callbacks and teardown run on the main run loop. Stop on view dismissal.
final class BluetoothActivityTest: ObservableObject {
    @Published private(set) var remaining = 0
    @Published private(set) var results: BluetoothActivity?
    @Published private(set) var failed = false
    private var counts = BluetoothActivity()
    private var timer: Timer?
    private var device: IOHIDDevice?
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)

    func start() {
        guard device == nil else { return }
        let manager = IOHIDManagerCreate(nil, 0)
        let match: [String: Any] = ["VendorID": 0x3554, "ProductID": 0xF533,
                                    "Product": "Dragonfly 3 Master", "Transport": "Bluetooth Low Energy"]
        IOHIDManagerSetDeviceMatching(manager, match as CFDictionary)
        results = nil
        guard isHIDListenAccessGranted(),
              let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>, devices.count == 1,
              let mouse = devices.first, IOHIDDeviceOpen(mouse, 0) == kIOReturnSuccess else {
            failed = true
            return
        }
        device = mouse
        counts = BluetoothActivity()
        results = counts
        failed = false
        remaining = 60
        IOHIDDeviceRegisterInputReportCallback(mouse, buffer, 64, { context, result, _, _, id, bytes, count in
            guard let context, result == kIOReturnSuccess, count > 0, count <= 64 else { return }
            let owner = Unmanaged<BluetoothActivityTest>.fromOpaque(context).takeUnretainedValue()
            owner.counts.receive(id: id, bytes: UnsafeBufferPointer(start: bytes, count: count))
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(mouse, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        let deadline = ProcessInfo.processInfo.systemUptime + 60
        let tick = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.results = self.counts
            self.remaining = max(0, Int(ceil(deadline - ProcessInfo.processInfo.systemUptime)))
            if self.remaining == 0 { self.stop() }
        }
        timer = tick
        RunLoop.main.add(tick, forMode: .common)
    }

    func stop() {
        guard let device else { return }
        timer?.invalidate()
        timer = nil
        IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDDeviceRegisterInputReportCallback(device, buffer, 64, nil, nil)
        IOHIDDeviceClose(device, 0)
        self.device = nil
        results = counts
        remaining = 0
    }

    deinit {
        stop()
        buffer.deallocate()
    }
}
