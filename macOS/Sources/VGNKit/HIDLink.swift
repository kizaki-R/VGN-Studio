import Foundation
import IOKit.hid

/// VGN's USB vendor ID (also seen as "Compx" in the macOS registry).
public let vgnVendorID = 0x391D

/// The vendor-defined top-level collection VGN HUB talks to.
public let vgnUsagePage = 0xFF05
public let vgnUsage = 0x00

/// Report ID used by the VGN mouse protocol in the web hub's `da` class.
public let vgnProtocolReportID: UInt32 = 0x08
public let vgnFrameLength = 16

public enum HIDProbeError: Error, CustomStringConvertible, Sendable {
    case managerOpen(IOReturn)
    case deviceNotFound
    case bluetoothOnly
    case openFailed(IOReturn)
    case setReportFailed(IOReturn)
    case timeout(command: UInt8, seconds: Double)
    case shortReport(Int)

    public var description: String {
        switch self {
        case .managerOpen(let code):
            if Self.isNotPermitted(code) {
                return "需要「輸入監控」權限才能連接滑鼠（IOHIDManagerOpen: \(ioReturnName(code))）"
            }
            return "IOHIDManagerOpen failed: \(ioReturnName(code))"
        case .bluetoothOnly: return "Dragonfly is connected via Bluetooth. Use the USB receiver or cable for settings."
        case .deviceNotFound:
            return "No VGN vendor collection (usage page 0xFF05, usage 0) found"
        case .openFailed(let code):
            return "IOHIDDeviceOpen failed: \(ioReturnName(code))"
        case .setReportFailed(let code):
            return "IOHIDDeviceSetReport failed: \(ioReturnName(code))"
        case .timeout(let command, let seconds):
            return String(format: "No reply for command 0x%02X within %.2fs", command, seconds)
        case .shortReport(let n):
            return "Input report shorter than 16 bytes (\(n))"
        }
    }

    public var isNotPermittedError: Bool {
        switch self {
        case .managerOpen(let code), .openFailed(let code), .setReportFailed(let code):
            return Self.isNotPermitted(code)
        default:
            return false
        }
    }

    static func isNotPermitted(_ code: IOReturn) -> Bool {
        UInt32(bitPattern: code) == 0xE00002E2 || code == kIOReturnNotPrivileged
    }
}

/// macOS gates IOHIDManager/IOHIDDevice access behind Input Monitoring
/// (TCC ListenEvent) for standalone .app bundles launched by LaunchServices.
/// Terminals that already hold Input Monitoring pass this automatically.
public func isHIDListenAccessGranted() -> Bool {
    IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
}

@discardableResult
public func requestHIDListenAccess() -> Bool {
    IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
}

public func ioReturnName(_ code: IOReturn) -> String {
    let text = String(cString: mach_error_string(code))
    return String(format: "0x%08X (%@)", UInt32(bitPattern: code), text)
}

private func hidProperty(_ device: IOHIDDevice, _ key: String) -> Any? {
    IOHIDDeviceGetProperty(device, key as CFString)
}

func hidInt(_ device: IOHIDDevice, _ key: String) -> Int? {
    if let n = hidProperty(device, key) as? NSNumber { return n.intValue }
    return hidProperty(device, key) as? Int
}

func hidString(_ device: IOHIDDevice, _ key: String) -> String? {
    hidProperty(device, key) as? String
}

func hidData(_ device: IOHIDDevice, _ key: String) -> Data? {
    if let d = hidProperty(device, key) as? Data { return d }
    return nil
}

public struct HIDCollection: CustomStringConvertible {
    let device: IOHIDDevice
    public let product: String
    public let vendorID: Int
    public let productID: Int
    public let usagePage: Int
    public let usage: Int
    public let transport: String
    public let locationID: Int
    public let maxInput: Int
    public let maxOutput: Int
    public let maxFeature: Int
    public let reportDescriptor: Data

    public var description: String {
        "\(product) \(String(format: "%04X:%04X", vendorID, productID)) usagePage=0x\(String(usagePage, radix: 16, uppercase: true)) usage=0x\(String(usage, radix: 16, uppercase: true)) transport=\(transport) in=\(maxInput) out=\(maxOutput) feature=\(maxFeature)"
    }

    static func from(_ device: IOHIDDevice) -> HIDCollection? {
        guard let product = hidString(device, kIOHIDProductKey as String),
              let vendorID = hidInt(device, kIOHIDVendorIDKey as String),
              let productID = hidInt(device, kIOHIDProductIDKey as String),
              let usagePage = hidInt(device, kIOHIDPrimaryUsagePageKey as String),
              let usage = hidInt(device, kIOHIDPrimaryUsageKey as String)
        else { return nil }
        return HIDCollection(
            device: device,
            product: product,
            vendorID: vendorID,
            productID: productID,
            usagePage: usagePage,
            usage: usage,
            transport: hidString(device, kIOHIDTransportKey as String) ?? "?",
            locationID: hidInt(device, kIOHIDLocationIDKey as String) ?? 0,
            maxInput: hidInt(device, kIOHIDMaxInputReportSizeKey as String) ?? 0,
            maxOutput: hidInt(device, kIOHIDMaxOutputReportSizeKey as String) ?? 0,
            maxFeature: hidInt(device, kIOHIDMaxFeatureReportSizeKey as String) ?? 0,
            reportDescriptor: hidData(device, kIOHIDReportDescriptorKey as String) ?? Data()
        )
    }
}

/// Owns an IOHIDManager and exposes the collection matching VGN's vendor page.
///
/// Transport for the VGN vendor collection. Higher layers choose which frames
/// to send; `transfer` itself just writes one 16-byte report and waits for a
/// matching reply.
public final class VGNDeviceLink {
    let manager: IOHIDManager
    public let collection: HIDCollection
    let device: IOHIDDevice
    public let allCollections: [HIDCollection]

    private var inputBuffer: UnsafeMutablePointer<UInt8>
    private let inputBufferCapacity: Int
    private var waitingMatcher: (([UInt8]) -> Bool)?
    private var waitingResponse: [UInt8]?
    public private(set) var droppedNonProtocolReports = 0
    public private(set) var reportsWithIDPrefix = 0
    public private(set) var reportsWithoutIDPrefix = 0
    public private(set) var receivedFrames = 0

    /// Discover the Bluetooth identity without opening a keyboard or pointer.
    /// The Bluetooth HID descriptor has no VGN configuration collection.
    public static func bluetoothDragonflyPresent() -> Bool {
        let probe = IOHIDManagerCreate(kCFAllocatorDefault, 0)
        let match = [kIOHIDVendorIDKey as String: 0x3554, kIOHIDProductIDKey as String: 0xF533]
        IOHIDManagerSetDeviceMatching(probe, match as CFDictionary)
        let devices = (IOHIDManagerCopyDevices(probe) as? Set<IOHIDDevice>) ?? []
        return devices.contains {
            hidString($0, kIOHIDTransportKey as String)?.hasPrefix("Bluetooth") == true &&
            hidString($0, kIOHIDProductKey as String)?.contains("Dragonfly 3 Master") == true
        }
    }

    public init(vendorCollectionOnly: Bool = false, preferBluetoothStatus: Bool = false) throws {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        self.manager = manager

        // Match the vendor ID only; pick the vendor collection in software so
        // we can also show every VGN interface in `list`.
        var match = [kIOHIDVendorIDKey as String: vgnVendorID]
        if vendorCollectionOnly {
            match[kIOHIDPrimaryUsagePageKey as String] = vgnUsagePage
            match[kIOHIDPrimaryUsageKey as String] = vgnUsage
        }
        IOHIDManagerSetDeviceMatching(manager, match as CFDictionary)

        // A dongle can remain plugged in while its mouse is on BLE. Skip
        // USB polling in that case, but keep a direct wired link preferred.
        if vendorCollectionOnly {
            let devices = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>) ?? []
            let wired = devices.contains { hidInt($0, kIOHIDProductIDKey as String) == 0x1005 }
            if !wired && (devices.isEmpty || preferBluetoothStatus || !isHIDListenAccessGranted()),
               Self.bluetoothDragonflyPresent() { throw HIDProbeError.bluetoothOnly }
        }

        // Explicitly request Input Monitoring access for standalone .app
        // launches instead of silently failing with kIOReturnNotPermitted.
        if IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) != kIOHIDAccessTypeGranted {
            _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        }

        let openResult = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        guard openResult == kIOReturnSuccess else { throw HIDProbeError.managerOpen(openResult) }

        let devices = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>) ?? []
        let collections = devices.compactMap(HIDCollection.from)
        self.allCollections = collections.sorted { ($0.usagePage, $0.usage) < ($1.usagePage, $1.usage) }

        let candidates = collections.filter { $0.usagePage == vgnUsagePage && $0.usage == vgnUsage }
        // Prefer the wired mouse when its receiver is still plugged in.
        guard let chosen = candidates.first(where: { $0.productID == 0x1005 }) ?? candidates.first else {
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
            if Self.bluetoothDragonflyPresent() { throw HIDProbeError.bluetoothOnly }
            throw HIDProbeError.deviceNotFound
        }
        self.collection = chosen
        self.device = chosen.device

        self.inputBufferCapacity = max(chosen.maxInput, 64) + 8
        self.inputBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: inputBufferCapacity)
        self.inputBuffer.initialize(repeating: 0, count: inputBufferCapacity)

        IOHIDDeviceRegisterInputReportCallback(
            device,
            inputBuffer,
            inputBufferCapacity,
            vgnInputReportCallback,
            Unmanaged.passUnretained(self).toOpaque()
        )
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
    }

    deinit {
        IOHIDDeviceRegisterInputReportCallback(device, inputBuffer, inputBufferCapacity, nil, nil)
        IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        inputBuffer.deinitialize(count: inputBufferCapacity)
        inputBuffer.deallocate()
    }

    fileprivate func accept(reportID: UInt32, reportType: IOHIDReportType, bytes: UnsafeBufferPointer<UInt8>) {
        guard reportID == vgnProtocolReportID, reportType == kIOHIDReportTypeInput else {
            droppedNonProtocolReports += 1
            return
        }
        var frame = Array(bytes)
        // macOS' IOHIDDevice callback includes the report-ID byte for numbered
        // reports. Be liberal and accept either layout while logging which one
        // this machine uses.
        if frame.count == vgnFrameLength + 1 {
            guard frame.first == UInt8(vgnProtocolReportID) else { return }
            reportsWithIDPrefix += 1
            frame.removeFirst()
        } else {
            reportsWithoutIDPrefix += 1
        }
        guard frame.count == vgnFrameLength else { return }
        // Receiver settings replies use the report-8 checksum. Discard
        // corrupt packets while the current request still has time left.
        if collection.productID == 0x1A05, [3, 4, 8].contains(frame[0]),
           VGNMouseSession.checksum(frame) != frame[15] { return }
        receivedFrames += 1
        if let matcher = waitingMatcher, matcher(frame) {
            waitingResponse = frame
            waitingMatcher = nil
        }
    }

    /// Send one 16-byte query frame as HID output report 8 and wait for a reply
    /// frame accepted by `match`. No retries: callers see timeouts explicitly.
    public func transfer(_ frame: [UInt8], timeout: TimeInterval, match: @escaping ([UInt8]) -> Bool) throws -> [UInt8] {
        precondition(frame.count == vgnFrameLength)
        waitingResponse = nil
        waitingMatcher = match
        defer { waitingMatcher = nil }

        // hidapi on macOS passes the report ID as the first byte of the buffer
        // and also as the reportID argument for numbered reports.
        var packet = [UInt8(vgnProtocolReportID)]
        packet.append(contentsOf: frame)
        let result: IOReturn = packet.withUnsafeBufferPointer { buffer in
            IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(vgnProtocolReportID), buffer.baseAddress!, buffer.count)
        }
        guard result == kIOReturnSuccess else { throw HIDProbeError.setReportFailed(result) }

        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while waitingResponse == nil && ProcessInfo.processInfo.systemUptime < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
        if let response = waitingResponse { return response }
        throw HIDProbeError.timeout(command: frame[0], seconds: timeout)
    }
}

/// The minimal transport used by `VGNMouseSession`. Keeping this separate
/// lets protocol tests drive a virtual device without touching real HID.
public protocol VGNTransport: AnyObject {
    var productID: Int { get }
    var productString: String { get }
    func transfer(_ frame: [UInt8], timeout: TimeInterval, match: @escaping ([UInt8]) -> Bool) throws -> [UInt8]
}

extension VGNDeviceLink: VGNTransport {
    public var productID: Int { collection.productID }
    public var productString: String { collection.product }
}

private func vgnInputReportCallback(
    context: UnsafeMutableRawPointer?,
    result: IOReturn,
    sender: UnsafeMutableRawPointer?,
    reportType: IOHIDReportType,
    reportID: UInt32,
    report: UnsafeMutablePointer<UInt8>,
    reportLength: CFIndex
) {
    guard let context, result == kIOReturnSuccess, reportLength > 0 else { return }
    let link = Unmanaged<VGNDeviceLink>.fromOpaque(context).takeUnretainedValue()
    let buffer = UnsafeBufferPointer(start: report, count: reportLength)
    link.accept(reportID: reportID, reportType: reportType, bytes: buffer)
}

public func hex(_ bytes: [UInt8], group: Int = 1) -> String {
    var parts: [String] = []
    var i = 0
    while i < bytes.count {
        let end = min(i + group, bytes.count)
        parts.append(bytes[i..<end].map { String(format: "%02X", $0) }.joined())
        i = end
    }
    return parts.joined(separator: " ")
}
