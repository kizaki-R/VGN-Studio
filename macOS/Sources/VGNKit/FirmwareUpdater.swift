import Foundation
import IOKit.hid

/// Native port of the firmware container parser and `qo` (JM mouse) flashing
/// protocol from VGN HUB's `FwUpgrade` + `class qo`.
///
/// Safety properties built into the format and mirrored here:
///   - 8192-byte header with `0x55555555 - sum(bytes 8..<headerLen)` CRC check.
///   - Every image declares its own `normalDevice` and `bootDevice` VID/PID
///     strings (`vid_xxxx` / `pid_xxxx`) at offsets 279 and 151.
///   - `enterBoot`, `prepareBoot` and flash-write templates come from the
///     `.bin` header itself, so per-model vendor command sequences are respected.

public struct FirmwareDeviceID: Equatable, Sendable, CustomStringConvertible {
    public let vendorID: UInt16
    public let productID: UInt16

    public var description: String {
        String(format: "0x%04X / 0x%04X", vendorID, productID)
    }

    public var compactHex: String {
        String(format: "vid_%04x pid_%04x", vendorID, productID)
    }
}

public enum FirmwareError: Error, CustomStringConvertible {
    case fileTooSmall
    case badHeaderLength
    case badHeaderCRC
    case badFirmwareLength
    case badSlaveImage
    case missingDeviceID(String)
    case unsupportedMode
    case deviceNotFound(String)
    case bootTimeout
    case writeFailed(String)
    case deviceReportedError

    public var description: String {
        switch self {
        case .fileTooSmall: return "Firmware file smaller than 8192-byte header"
        case .badHeaderLength: return "Invalid header length field"
        case .badHeaderCRC: return "Header CRC mismatch (expected 0x55555555 checksum)"
        case .badFirmwareLength: return "Invalid or truncated firmware payload length"
        case .badSlaveImage: return "Slave firmware image incomplete or invalid"
        case .missingDeviceID(let which): return "Missing valid vid_/pid_ for \(which) in header"
        case .unsupportedMode: return "Current USB VID/PID does not match normalDevice or bootDevice in firmware"
        case .deviceNotFound(let d): return "Device not found: \(d)"
        case .bootTimeout: return "Mouse did not report ready-to-upgrade state in time"
        case .writeFailed(let why): return "Flash write failed: \(why)"
        case .deviceReportedError: return "Device bootloader reported an error (0x5A 0xA5)"
        }
    }
}

public struct FirmwareImageInfo: Sendable {
    public let fileStart: Int
    public let firmwareLength: Int
    public let slaveAddress: Int
    public let bootDevice: FirmwareDeviceID
    public let normalDevice: FirmwareDeviceID

    public struct CommandBlock: Sendable {
        public let reportID: UInt8
        public let payload: [UInt8]
        public let isFeature: Bool
        public let fullReport: [UInt8] // [reportID] + payload
    }

    public enum CommandKind {
        case enterBoot     // offset 407
        case prepareBoot   // offset 471
        case writeBlock    // offset 535
    }

    public static let headerSize = 8192
    public static let enterBootOffset = 407
    public static let prepareBootOffset = 471
    public static let writeBlockOffset = 535
    public static let bootIDOffset = 151
    public static let normalIDOffset = 279

    public func commandBlock(_ kind: CommandKind, in data: [UInt8]) -> CommandBlock {
        let off: Int
        switch kind {
        case .enterBoot: off = fileStart + Self.enterBootOffset
        case .prepareBoot: off = fileStart + Self.prepareBootOffset
        case .writeBlock: off = fileStart + Self.writeBlockOffset
        }
        let len = Int(data[off])
        let isFeature = data[off + 1] > 0
        // JS: sendCommand(e.slice(2, 2 + e[0])) — e[0] (report id) + payload
        let maxLen = max(1, min(len, 62))
        let report = Array(data[(off + 2)..<(off + 2 + maxLen)])
        return CommandBlock(reportID: report[0], payload: Array(report.dropFirst()), isFeature: isFeature, fullReport: report)
    }

    /// Build the 49-byte `o` template used by `deviceFwUpgrade`.
    public func writePacketTemplate(in data: [UInt8]) -> (totalLen: Int, isFeature: Bool, baseAddress: UInt32, reportID: UInt8, commandByte: UInt8) {
        let off = fileStart + Self.writeBlockOffset
        let totalLen = max(10, min(Int(data[off]), 49))
        let isFeature = data[off + 1] > 0
        let cmdByte = data[off + 2]
        let a = (UInt32(data[off + 7]) << 24) | (UInt32(data[off + 8]) << 16) | (UInt32(data[off + 9]) << 8) | UInt32(data[off + 10])
        return (totalLen, isFeature, a, data[off + 2], cmdByte)
    }

    /// Mirrors the body of `qo.deviceFwUpgrade` packet construction so it can
    /// be unit-tested byte-for-byte without hardware.
    public func buildFlashPacket(template: (totalLen: Int, isFeature: Bool, baseAddress: UInt32, reportID: UInt8, commandByte: UInt8),
                                 address: UInt32,
                                 payloadBytes: [UInt8],
                                 isLast: Bool) -> (totalLen: Int, isFeature: Bool, reportID: UInt8, frame49: [UInt8]) {
        let len = min(payloadBytes.count, 32)
        var o = [UInt8](repeating: 255, count: 49)
        for i in 0..<17 { o[i] = 0 }
        o[0] = template.commandByte
        o[1] = 177 // 0xB1
        o[2] = isLast ? 193 : 192 // 0xC1 last chunk, 0xC0 normal
        o[3] = UInt8(len)
        o[4] = 0
        o[5] = UInt8((address >> 24) & 0xFF)
        o[6] = UInt8((address >> 16) & 0xFF)
        o[7] = UInt8((address >> 8) & 0xFF)
        o[8] = UInt8(address & 0xFF)
        for i in 0..<len { o[17 + i] = payloadBytes[i] }
        return (template.totalLen, template.isFeature, template.reportID, o)
    }
}

public struct FirmwarePackage: Sendable {
    public let data: [UInt8]
    public let master: FirmwareImageInfo
    public let slave: FirmwareImageInfo?

    private static func readU32LE(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
        UInt32(bytes[offset]) | (UInt32(bytes[offset + 1]) << 8) | (UInt32(bytes[offset + 2]) << 16) | (UInt32(bytes[offset + 3]) << 24)
    }

    private static func parseImage(_ data: [UInt8], offset: Int) throws -> FirmwareImageInfo {
        guard offset >= 0, offset + FirmwareImageInfo.headerSize <= data.count else {
            throw FirmwareError.fileTooSmall
        }
        let sub = Array(data[offset...])
        let headerLen = Int(readU32LE(sub, 4))
        guard headerLen >= 8, headerLen <= sub.count else { throw FirmwareError.badHeaderLength }

        var sum: UInt64 = 0
        for i in 8..<headerLen { sum += UInt64(sub[i]) }
        let expected = UInt32(truncatingIfNeeded: Int64(0x55555555) - Int64(sum))
        guard readU32LE(sub, 0) == expected else { throw FirmwareError.badHeaderCRC }

        let fwLen = Int(readU32LE(sub, 8))
        let slaveAddr = Int(readU32LE(sub, 12))
        guard fwLen > 0, offset + FirmwareImageInfo.headerSize + fwLen <= data.count else {
            throw FirmwareError.badFirmwareLength
        }

        func deviceID(at rel: Int, label: String) throws -> FirmwareDeviceID {
            let slice = sub[rel..<(rel + 64)].filter { $0 != 0 }
            guard let text = String(bytes: slice, encoding: .utf8),
                  let vidRange = text.range(of: #"vid_([0-9a-fA-F]+)"#, options: .regularExpression),
                  let pidRange = text.range(of: #"pid_([0-9a-fA-F]+)"#, options: .regularExpression)
            else { throw FirmwareError.missingDeviceID(label) }
            let vidStr = String(text[vidRange].dropFirst(4))
            let pidStr = String(text[pidRange].dropFirst(4))
            guard let vid = UInt16(vidStr, radix: 16), let pid = UInt16(pidStr, radix: 16) else {
                throw FirmwareError.missingDeviceID(label)
            }
            return FirmwareDeviceID(vendorID: vid, productID: pid)
        }

        return FirmwareImageInfo(
            fileStart: offset,
            firmwareLength: fwLen,
            slaveAddress: slaveAddr,
            bootDevice: try deviceID(at: FirmwareImageInfo.bootIDOffset, label: "Boot"),
            normalDevice: try deviceID(at: FirmwareImageInfo.normalIDOffset, label: "Normal")
        )
    }

    public init(data: [UInt8]) throws {
        guard data.count >= FirmwareImageInfo.headerSize else { throw FirmwareError.fileTooSmall }
        self.data = data
        self.master = try Self.parseImage(data, offset: 0)
        if master.slaveAddress > 0 {
            do {
                self.slave = try Self.parseImage(data, offset: master.slaveAddress)
            } catch {
                throw FirmwareError.badSlaveImage
            }
        } else {
            self.slave = nil
        }
    }

    /// Returns ".normal" or ".boot" when the connected USB VID/PID matches.
    public func matchMode(forVendorID vid: Int, productID pid: Int) -> String? {
        if master.normalDevice.vendorID == vid && master.normalDevice.productID == pid { return "normal" }
        if master.bootDevice.vendorID == vid && master.bootDevice.productID == pid { return "boot" }
        return nil
    }
}

// MARK: - Native IOKit flashing session (run on a dedicated worker thread)

private final class HIDBox {
    var received: [UInt8] = []
    var canUpgrade = false
    var phaseCompleted = false
    var failed = false
    var progressPct = -1
    var onProgress: ((Int) -> Void)?
}

private final class BootHIDSession {
    let manager: IOHIDManager
    let box = HIDBox()
    private var buffers: [UnsafeMutablePointer<UInt8>] = []
    private var devices: [IOHIDDevice] = []
    private(set) var sendDevice: IOHIDDevice?

    init?(vendorID: UInt16, productID: UInt16, preferFeatureReport6: Bool = true) {
        let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        manager = m
        IOHIDManagerSetDeviceMatching(m, [kIOHIDVendorIDKey as String: Int(vendorID), kIOHIDProductIDKey as String: Int(productID)] as CFDictionary)
        IOHIDManagerScheduleWithRunLoop(m, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        if isHIDListenAccessGranted() != true { _ = requestHIDListenAccess() }
        guard IOHIDManagerOpen(m, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else { return nil }

        let set = (IOHIDManagerCopyDevices(m) as? Set<IOHIDDevice>) ?? []
        let all = Array(set)
        guard !all.isEmpty else { return nil }

        // Register input callbacks on every matching device (like qo's responseDevices).
        for dev in all {
            let b = UnsafeMutablePointer<UInt8>.allocate(capacity: 256)
            b.initialize(repeating: 0, count: 256)
            buffers.append(b)
            devices.append(dev)
            IOHIDDeviceRegisterInputReportCallback(dev, b, 256, { ctx, _, _, reportType, reportID, report, len in
                guard let ctx, reportType == kIOHIDReportTypeInput, len > 0 else { return }
                let box = Unmanaged<HIDBox>.fromOpaque(ctx).takeUnretainedValue()
                var arr = Array(UnsafeBufferPointer(start: report, count: len))
                // Strip macOS report-ID prefix so layout matches WebHID e.data.
                if arr.count > 1, arr[0] == UInt8(reportID) { arr.removeFirst() }
                guard arr.count >= 4 else { return }
                box.received = arr
                if arr[0] == 91, arr[1] == 181 { // 0x5B, 0xB5
                    if arr.count > 3, arr[3] == 1 { box.canUpgrade = true }
                    if arr[2] == 3, arr.count > 3, arr[3] != box.progressPct {
                        box.progressPct = Int(arr[3])
                        box.onProgress?(Int(arr[3]))
                    }
                    if arr[2] == 136 { box.phaseCompleted = true } // 0x88 complete
                } else if arr[0] == 90, arr[1] == 165 { // 0x5A, 0xA5 error
                    box.failed = true
                }
            }, Unmanaged.passUnretained(box).toOpaque())
        }

        // Pick send device: feature report 6 first, else input+output, else first.
        if preferFeatureReport6, let d6 = all.first(where: { Self.hasFeatureReport6($0) }) {
            sendDevice = d6
        } else {
            sendDevice = all.first
        }
        if sendDevice == nil { sendDevice = all.first }
    }

    private static func hasFeatureReport6(_ dev: IOHIDDevice) -> Bool {
        guard let data = IOHIDDeviceGetProperty(dev, kIOHIDReportDescriptorKey as CFString) as? Data else { return false }
        let bytes = [UInt8](data)
        guard bytes.count > 3 else { return false }
        for i in 0..<(bytes.count - 3) where bytes[i] == 0x85 && bytes[i + 1] == 0x06 {
            for j in (i + 2)..<min(i + 40, bytes.count - 1) where bytes[j] == 0xB1 || bytes[j] == 0xB2 {
                return true
            }
        }
        return false
    }

    func send(reportID: UInt8, payload: [UInt8], isFeature: Bool) throws {
        guard let dev = sendDevice else { throw FirmwareError.deviceNotFound("send handle") }
        var packet = [reportID] + payload
        let type = isFeature ? kIOHIDReportTypeFeature : kIOHIDReportTypeOutput
        let rc = packet.withUnsafeMutableBufferPointer { p in
            IOHIDDeviceSetReport(dev, type, CFIndex(reportID), p.baseAddress!, p.count)
        }
        guard rc == kIOReturnSuccess else {
            throw FirmwareError.writeFailed("IOHIDDeviceSetReport rc=0x\(String(format: "%08X", UInt32(bitPattern: rc)))")
        }
    }

    func pump(_ milliseconds: Int) {
        RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(Double(milliseconds) / 1000.0))
    }

    func close() {
        for (index, d) in devices.enumerated() where index < buffers.count {
            IOHIDDeviceRegisterInputReportCallback(d, buffers[index], 256, nil, nil)
        }
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        for b in buffers { b.deallocate() }
        buffers = []
        devices = []
    }

    deinit { close() }
}

private func findIOHIDBootSession(_ id: FirmwareDeviceID) -> BootHIDSession? {
    BootHIDSession(vendorID: id.vendorID, productID: id.productID)
}

private func findNormalSession(_ id: FirmwareDeviceID) -> BootHIDSession? {
    BootHIDSession(vendorID: id.vendorID, productID: id.productID)
}

public enum FirmwareFlasher {
    /// Runs blocking on the calling thread (call from a background queue/thread).
    public static func flash(
        package: FirmwarePackage,
        connectedVendorID: Int,
        connectedProductID: Int,
        progress: @escaping (Double) -> Void,
        log: @escaping (String) -> Void
    ) throws {
        guard connectedVendorID == vgnVendorID, connectedProductID == 0x1005,
              let mode = package.matchMode(forVendorID: connectedVendorID, productID: connectedProductID),
              mode == "normal" else { throw FirmwareError.unsupportedMode }
        // Never rely on the reading from when the confirmation dialog was opened.
        let live = try VGNMouseSession(link: VGNDeviceLink(vendorCollectionOnly: true)).readForBackup()
        guard live.allowsFirmwareUpdate else { throw FirmwareError.unsupportedMode }
        if let receiver = package.slave?.normalDevice {
            guard receiver.vendorID == vgnVendorID, [0x1005, 0x1A05].contains(receiver.productID)
            else { throw FirmwareError.unsupportedMode }
        }
        _ = try VGNBackupStore.save(live)
        log("Firmware verified: \(package.master.firmwareLength) bytes, boot \(package.master.bootDevice), normal \(package.master.normalDevice)")
        progress(0)
        if let slave = package.slave {
            try runDual(package: package, master: package.master, slave: slave,
                        expectedNormal: package.master.normalDevice, progress: progress, log: log)
        } else {
            try upgradeImage(
                package: package,
                info: package.master,
                phase: "single",
                matchMode: mode,
                transition: "automatic",
                expectedNormal: package.master.normalDevice,
                progress: progress,
                log: log
            )
        }
        DispatchQueue.main.async { progress(100) }
    }

    private static func runDual(package: FirmwarePackage, master: FirmwareImageInfo, slave: FirmwareImageInfo,
                                expectedNormal: FirmwareDeviceID,
                                progress: @escaping (Double) -> Void, log: @escaping (String) -> Void) throws {
        log("Dual-chip image: flashing slave/receiver image first…")
        try upgradeImage(package: package, info: slave, phase: "slave", matchMode: "normal",
                         transition: "automatic", expectedNormal: expectedNormal,
                         progress: { v in progress(min(49, v * 0.5)) }, log: log)
        log("Slave phase completed; waiting for re-enumeration…")
        let deadline = Date().addingTimeInterval(10)
        var reenum: BootHIDSession?
        while Date() < deadline, reenum == nil {
            reenum = findNormalSession(expectedNormal)
            if reenum == nil { Thread.sleep(forTimeInterval: 0.25) }
        }
        reenum?.close()
        guard reenum != nil else { throw FirmwareError.deviceNotFound("re-enumeration after slave phase") }

        // Master phase uses master's boot/normal IDs; start with automatic/deferred as in qo.
        try upgradeImage(package: package, info: master, phase: "master", matchMode: "boot",
                         transition: "deferred", expectedNormal: expectedNormal,
                         progress: { v in progress(min(99, 50 + v * 0.5)) }, log: log)
        progress(100)
    }

    private static func upgradeImage(
        package: FirmwarePackage,
        info: FirmwareImageInfo,
        phase: String,
        matchMode: String,
        transition: String,
        expectedNormal: FirmwareDeviceID,
        progress: @escaping (Double) -> Void,
        log: @escaping (String) -> Void
    ) throws {
        var bootTransitionStarted = false
        var bootSession: BootHIDSession?

        // Find already-openable boot device first.
        bootSession = findIOHIDBootSession(info.bootDevice)

        if bootSession == nil && matchMode == "normal" && !bootTransitionStarted {
            guard let normal = findNormalSession(info.normalDevice) else {
                throw FirmwareError.deviceNotFound("normal mode mouse \(info.normalDevice)")
            }
            let enterCmd = info.commandBlock(.enterBoot, in: package.data)
            log("Sending enterBoot command (report 0x\(String(format: "%02X", enterCmd.reportID)), feature=\(enterCmd.isFeature))…")
            try normal.send(reportID: enterCmd.reportID, payload: enterCmd.payload, isFeature: enterCmd.isFeature)
            normal.close()
            bootTransitionStarted = true
            log("Waiting 3s for bootloader USB re-enumeration…")
            Thread.sleep(forTimeInterval: 3.0)
        }

        // Find boot device (poll up to 6s).
        let deadline = Date().addingTimeInterval(6)
        while bootSession == nil && Date() < deadline {
            bootSession = findIOHIDBootSession(info.bootDevice)
            if bootSession == nil { Thread.sleep(forTimeInterval: 0.25) }
        }

        // Native fallback: if still not in boot and normal device visible, send enterBoot again.
        if bootSession == nil, let normal = findNormalSession(expectedNormal) {
            let enterCmd = info.commandBlock(.enterBoot, in: package.data)
            try? normal.send(reportID: enterCmd.reportID, payload: enterCmd.payload, isFeature: enterCmd.isFeature)
            normal.close()
            Thread.sleep(forTimeInterval: 3.0)
            bootSession = findIOHIDBootSession(info.bootDevice)
        }

        guard let session = bootSession else {
            throw FirmwareError.deviceNotFound("Bootloader \(info.bootDevice)")
        }
        defer { session.close() }

        // Reset state and send prepareBoot.
        session.box.canUpgrade = false
        session.box.phaseCompleted = false
        session.box.failed = false
        let prep = info.commandBlock(.prepareBoot, in: package.data)
        log("Boot device opened. Sending prepareBoot…")
        try session.send(reportID: prep.reportID, payload: prep.payload, isFeature: prep.isFeature)

        // Wait up to 6s for canUpgrade (0x5B 0xB5 byte3==1).
        let readyDeadline = Date().addingTimeInterval(6)
        while !session.box.canUpgrade && Date() < readyDeadline {
            session.pump(20)
            if session.box.failed { throw FirmwareError.deviceReportedError }
        }
        guard session.box.canUpgrade else { throw FirmwareError.bootTimeout }

        log("Bootloader ready. Writing \(info.firmwareLength) bytes…")
        let tpl = info.writePacketTemplate(in: package.data)
        let totalPackets = (info.firmwareLength + 31) / 32
        var offset = 0
        var address = tpl.baseAddress
        var lastReported = -1
        session.box.onProgress = { pct in
            if pct > lastReported {
                lastReported = pct
                DispatchQueue.main.async { progress(Double(min(99, pct))) }
            }
        }

        for r in 0..<totalPackets {
            let remaining = info.firmwareLength - 32 * r
            let chunk = min(32, remaining)
            let start = info.fileStart + FirmwareImageInfo.headerSize + offset
            let slice = Array(package.data[start..<(start + chunk)])
            let pkt = info.buildFlashPacket(template: tpl, address: address, payloadBytes: slice, isLast: remaining <= 32)
            let frame = pkt.frame49
            let payload = Array(frame[1..<pkt.totalLen])
            try session.send(reportID: frame[0], payload: payload, isFeature: pkt.isFeature)

            if phase == "single" {
                // Mirrors waitForPacketAck: up to 5x3ms check addr bytes, then 5ms.
                var t = 0
                while t < 5 {
                    session.pump(3)
                    let rec = session.box.received
                    if rec.count > 7, frame[6] == rec[5], frame[7] == rec[6], frame[8] == rec[7] { break }
                    t += 1
                }
                session.pump(5)
            } else {
                session.pump(14)
            }

            let localPct = Int(Double(r + 1) / Double(totalPackets) * 99.0)
            if localPct != lastReported {
                lastReported = localPct
                DispatchQueue.main.async { progress(Double(localPct)) }
            }
            if session.box.failed { throw FirmwareError.deviceReportedError }
            offset += chunk
            address &+= UInt32(chunk)
        }

        log("Packets sent. Waiting for bootloader completion report…")
        let doneDeadline = Date().addingTimeInterval(180)
        while !session.box.phaseCompleted && !session.box.failed && Date() < doneDeadline {
            session.pump(50)
        }
        session.box.onProgress = nil
        guard session.box.phaseCompleted, !session.box.failed else {
            if session.box.failed { throw FirmwareError.deviceReportedError }
            throw FirmwareError.writeFailed("timeout waiting for 0x88 completion report")
        }
        log("Bootloader reported flash complete (0x88).")
        DispatchQueue.main.async { progress(100) }
    }
}
