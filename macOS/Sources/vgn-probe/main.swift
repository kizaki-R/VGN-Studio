import Foundation
import Darwin
import VGNKit

func emit(_ line: String = "") {
    print(line)
    fflush(stdout)
}

func usage() {
    emit("""
    vgn-probe — VGN mouse HID probe / backup / verified settings (macOS)

    USAGE
      vgn-probe list            Enumerate VGN HID collections
      vgn-probe probe [--raw]   Query a connected VGN mouse (read-only)
      vgn-probe backup [DIR]    Read and back up the 256-byte EEPROM page
      vgn-probe restore FILE --yes
                                Restore a backup (makes a safety backup first)
      vgn-probe set <setting> <value> [...]

    SETTINGS (writes are verified by reading back; supportsVerifiedWrites only)
      rate <125|250|500|1000|2000|4000|8000>
      dpi <stage 1-8> <value>          set both X and Y of a DPI stage
      dpi-color <stage 1-8> <#RRGGBB>
      active-dpi <stage 1-8>
      dpi-stages <1-8>
      lod <1mm|2mm>
      sleep <raw 1|3|6|12|30|60|90>
      motion-sync <on|off>
      angle <on|off>
      ripple <on|off>
      fps20k <on|off>
      angle-tune <-30...30>
      angle-tune-state <on|off>

    Every write saves a backup first. A write is refused unless the device is
    the exact Dragonfly 3 Master profile validated on this machine.

    `probe` itself is read-only.
    """)
}

func makeLink() throws -> VGNDeviceLink {
    do {
        return try VGNDeviceLink()
    } catch HIDProbeError.managerOpen(let code) {
        emit("Could not open IOHIDManager: \(ioReturnName(code))")
        emit("If this is kIOReturnNotPrivileged, grant Input Monitoring to the hosting terminal and retry.")
        throw HIDProbeError.managerOpen(code)
    }
}

func runList() throws {
    let link = try makeLink()
    emit("VGN HID collections on this Mac:")
    for c in link.allCollections {
        let marker = (c.usagePage == vgnUsagePage && c.usage == vgnUsage) ? "*" : " "
        emit(" \(marker) \(c)")
        emit("      descriptor: \(hex(Array(c.reportDescriptor)))")
    }
    let vendor = link.collection
    emit("")
    emit("Selected vendor collection: \(vendor.product) \(String(format: "%04X:%04X", vendor.vendorID, vendor.productID))")
    emit("Tip: run `vgn-probe probe --raw` for the read-only protocol query.")
}

enum CLIError: Error, CustomStringConvertible {
    case invalidArguments(String)
    case writeNotVerified(String)

    var description: String {
        switch self {
        case .invalidArguments(let reason): return "invalid arguments: \(reason)"
        case .writeNotVerified(let reason): return "write refused: \(reason)"
        }
    }
}

func readAwakeOrExplain(_ session: VGNMouseSession) throws -> VGNDeviceReading {
    do {
        return try session.readDevice()
    } catch VGNDeviceError.mouseOffline {
        fputs("Mouse is offline (asleep or not paired). Move/click it to wake it, then retry.\n", stderr)
        exit(2)
    }
}

func printCompactReading(_ r: VGNDeviceReading) {
    let q = r.config
    let dpiText = q.dpis.prefix(q.maxDPIStages).enumerated()
        .map { "\($0.offset + 1):\($0.element.x ?? -1)" }.joined(separator: " ")
    emit("  model=\(r.fingerprint.hubModelName) CID=\(r.fingerprint.cid) MID=\(r.fingerprint.mid) type=\(r.fingerprint.type) sensor=\(r.sensorType) dpiMax=\(r.dpiMax)")
    emit("  rate=\(q.reportRateHz.map { "\($0) Hz" } ?? "?")  stages=\(q.maxDPIStages)  active=\(q.currentDPIIndex + 1)  dpi=[\(dpiText)]")
    emit("  lodRaw=\(q.lodRaw) motionSync=\(q.motionSync) angle=\(q.angle) ripple=\(q.ripple) sleepRaw=\(q.sleepTimeRaw) angleTune=\(q.angleTune.map(String.init) ?? "?")/\(q.angleTuneState.map(String.init) ?? "?") fps20k=\(q.fps20k.map(String.init) ?? "?")")
    emit("  battery=\(r.batteryPercent.map { "\($0)%" } ?? "?")  version=\(r.deviceVersion ?? "?")  dongle=\(r.dongleVersion ?? "?")")
}

func makeWriter() throws -> (VGNDeviceLink, VGNMouseSession, VGNDeviceReading) {
    let link = try makeLink()
    let session = VGNMouseSession(link: link)
    let reading = try session.readForBackup()
    guard reading.supportsVerifiedWrites else {
        throw CLIError.writeNotVerified("device \(reading.fingerprint.hubModelName) (CID \(reading.fingerprint.cid), MID \(reading.fingerprint.mid), PID 0x\(String(format: "%04X", reading.productID))) is not the validated Dragonfly 3 Master profile")
    }
    return (link, session, reading)
}

func runBackup(directoryPath: String?) throws {
    let link = try makeLink()
    let session = VGNMouseSession(link: link)
    let reading = try session.readForBackup()
    let url: URL
    if let directoryPath {
        let dir = URL(fileURLWithPath: directoryPath, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = try VGNBackupStore.save(reading, directory: dir)
    } else {
        url = try VGNBackupStore.save(reading)
    }
    emit("Backup saved: \(url.path)")
    emit("  \(VGNBackup.hexString(Array(reading.flash.prefix(256))))")
    printCompactReading(reading)
}

func runRestore(filePath: String, confirmed: Bool) throws {
    guard confirmed else {
        throw CLIError.invalidArguments("restore requires --yes (it rewrites the 256-byte configuration page)")
    }
    let backup = try VGNBackupStore.load(from: URL(fileURLWithPath: filePath))
    guard let bytes = backup.flashBytes, bytes.count == 256 else {
        throw CLIError.invalidArguments("backup file does not contain 256 flash bytes")
    }
    let link = try makeLink()
    let session = VGNMouseSession(link: link)
    let current = try session.readForBackup()
    guard current.fingerprint.cid == backup.cid, current.fingerprint.mid == backup.mid else {
        throw CLIError.writeNotVerified("backup CID/MID \(backup.cid)/\(backup.mid) does not match device \(current.fingerprint.cid)/\(current.fingerprint.mid)")
    }
    emit("Saving current state before restore...")
    let safety = try VGNBackupStore.save(current)
    emit("Safety backup saved: \(safety.path)")
    try session.restoreFlashPage(bytes, expectedFingerprint: current.fingerprint)
    let after = try readAwakeOrExplain(session)
    emit("Restore wrote and verified 256 bytes.")
    printCompactReading(after)
}

func parseBool(_ text: String) throws -> Bool {
    switch text.lowercased() {
    case "on", "1", "true", "yes": return true
    case "off", "0", "false", "no": return false
    default: throw CLIError.invalidArguments("expected on/off, got \(text)")
    }
}

func parseInt(_ text: String, _ label: String) throws -> Int {
    guard let value = Int(text) else {
        throw CLIError.invalidArguments("\(label) must be an integer, got \(text)")
    }
    return value
}

func runSet(_ arguments: [String]) throws {
    guard arguments.count >= 2 else {
        throw CLIError.invalidArguments("usage: vgn-probe set <setting> <value> [...]; see `vgn-probe help`")
    }
    let setting = arguments[0]
    let value = arguments[1]
    let (_, session, before) = try makeWriter()

    // Reject invalid input before saving a backup or touching the device.
    var planDescription = ""
    switch setting {
    case "rate":
        let hz = try parseInt(value, "rate")
        guard before.reportRateChoices.contains(hz) else {
            throw CLIError.invalidArguments("rate must be one of \(before.reportRateChoices), got \(hz)")
        }
        planDescription = "rate \(hz) Hz"
    case "dpi":
        guard arguments.count >= 3 else { throw CLIError.invalidArguments("dpi needs <stage 1-8> <value>") }
        let stage = try parseInt(value, "stage")
        let dpi = try parseInt(arguments[2], "dpi")
        guard (1...8).contains(stage) else { throw CLIError.invalidArguments("stage must be 1...8") }
        guard before.validDPIValues.contains(dpi) else {
            throw CLIError.invalidArguments("DPI \(dpi) is not exactly representable for \(before.sensorType) (valid examples: 1200, 2000, 26100, 36000)")
        }
        planDescription = "DPI stage \(stage) = \(dpi)"
    case "dpi-color":
        guard arguments.count >= 3 else { throw CLIError.invalidArguments("dpi-color needs <stage 1-8> <#RRGGBB>") }
        let stage = try parseInt(value, "stage")
        guard (1...8).contains(stage) else { throw CLIError.invalidArguments("stage must be 1...8") }
        guard VGNCodec.rgbFromHex(arguments[2]) != nil else { throw CLIError.invalidArguments("colour must be #RRGGBB") }
        planDescription = "DPI colour stage \(stage) = \(arguments[2])"
    case "active-dpi":
        let stage = try parseInt(value, "stage")
        guard (1...before.config.maxDPIStages).contains(stage) else { throw CLIError.invalidArguments("active DPI port must be 1...\(before.config.maxDPIStages)") }
        planDescription = "active DPI stage = \(stage)"
    case "dpi-stages":
        let count = try parseInt(value, "count")
        guard (1...8).contains(count) else { throw CLIError.invalidArguments("dpi-stages must be 1...8") }
        planDescription = "DPI stage count = \(count)"
    case "lod":
        let lookup = value.replacingOccurrences(of: " ", with: "").lowercased()
        guard before.lodChoices.contains(where: { $0.label.replacingOccurrences(of: " ", with: "").lowercased() == lookup }) else {
            throw CLIError.invalidArguments("lod must be one of \(before.lodChoices.map { $0.label })")
        }
        planDescription = "LOD = \(value)"
    case "sleep":
        let raw = try parseInt(value, "sleep raw")
        guard before.sleepTimeChoices.contains(where: { Int($0.value) == raw }) else {
            throw CLIError.invalidArguments("sleep raw must be one of \(before.sleepTimeChoices.map { Int($0.value) })")
        }
        planDescription = "sleep time raw = \(raw)"
    case "motion-sync", "angle", "ripple", "fps20k", "angle-tune-state":
        _ = try parseBool(value)
        planDescription = "\(setting) = \(value)"
    case "angle-tune":
        let v = try parseInt(value, "angle tune")
        guard (-30...30).contains(v) else { throw CLIError.invalidArguments("angle-tune must be -30...30") }
        planDescription = "angle tune = \(v)"
    default:
        throw CLIError.invalidArguments("unknown setting \(setting)")
    }

    emit("Backing up current configuration before write...")
    let backupURL = try VGNBackupStore.save(before)
    emit("Backup saved: \(backupURL.path)")
    emit("Applying: \(planDescription)")

    switch setting {
    case "rate":
        try session.setReportRate(try parseInt(value, "rate"), maxRate: before.fingerprint.maxReportRate)
    case "dpi":
        let stage = try parseInt(value, "stage") - 1
        let dpi = try parseInt(arguments[2], "dpi")
        try session.setDPIRecord(stage: stage, x: dpi, y: dpi, sensorType: before.sensorType, dpiMax: before.dpiMax)
    case "dpi-color":
        let stage = try parseInt(value, "stage") - 1
        let rgb = VGNCodec.rgbFromHex(arguments[2])!
        try session.setDPIColor(stage: stage, rgb: rgb)
    case "active-dpi":
        try session.setCurrentDPIIndex(try parseInt(value, "stage") - 1)
    case "dpi-stages":
        let count = try parseInt(value, "count")
        if count <= before.config.currentDPIIndex {
            emit("Current active stage \(before.config.currentDPIIndex + 1) would be outside \(count) stage(s); switching active stage to \(count) first.")
            try session.setCurrentDPIIndex(count - 1)
        }
        try session.setMaxDPIStages(count)
    case "lod":
        let raw = before.lodChoices.first { $0.label.replacingOccurrences(of: " ", with: "").lowercased() == value.replacingOccurrences(of: " ", with: "").lowercased() }!.value
        try session.setLOD(raw, sensorType: before.sensorType)
    case "sleep":
        try session.setSleepTime(UInt8(try parseInt(value, "sleep raw")))
    case "motion-sync":
        try session.setMotionSync(try parseBool(value))
    case "angle":
        try session.setAngle(try parseBool(value))
    case "ripple":
        try session.setRipple(try parseBool(value))
    case "fps20k":
        try session.setFPS20K(try parseBool(value))
    case "angle-tune":
        try session.setAngleTune(try parseInt(value, "angle tune"))
    case "angle-tune-state":
        try session.setAngleTuneState(try parseBool(value))
    default:
        break
    }

    emit("Write acknowledged and read back. Reading full configuration to confirm...")
    let after = try readAwakeOrExplain(session)
    emit("Updated state:")
    printCompactReading(after)
}

func runProbe(raw: Bool) throws {
    let link = try makeLink()
    let chosen = link.collection

    emit("== VGN read-only HID probe ==")
    emit("USB product      : \(chosen.product)")
    emit("USB IDs          : vendor=0x\(String(format: "%04X", chosen.vendorID)) product=0x\(String(format: "%04X", chosen.productID))")
    emit("Collection       : usagePage=0x\(String(format: "%04X", chosen.usagePage)) usage=0x\(String(format: "%04X", chosen.usage)) transport=\(chosen.transport) location=0x\(String(format: "%08X", chosen.locationID))")
    emit("Report sizes     : max input=\(chosen.maxInput) output=\(chosen.maxOutput) feature=\(chosen.maxFeature)")
    emit("Report descriptor: \(hex(Array(chosen.reportDescriptor)))")
    emit("Other VGN HID collections: \(link.allCollections.count - 1)")
    for c in link.allCollections where !(c.usagePage == chosen.usagePage && c.usage == chosen.usage) {
        emit("  - \(c)")
    }
    emit("")
    emit("Note: the USB product string above is what the receiver firmware advertises.")
    emit("      VGN HUB names the mouse from CID/MID; the probe prints that separately below.")
    emit("")

    let session = VGNMouseSession(link: link)
    var fingerprint: VGNFingerprint?

    func basicQuery(_ op: VGNOpcode, timeout: TimeInterval = 1.0) -> VGNResponse? {
        do {
            let response = try session.request(op, timeout: timeout)
            let status = response.succeeded ? "OK" : "status=\(response.status)"
            emit("[\(op.description)] \(status) :: \(hex(response.bytes))")
            return response
        } catch {
            emit("[\(op.description)] ✗ \(error)")
            return nil
        }
    }

    // 1. Fingerprint (EncryptionData in the web hub).
    do {
        let (fp, response) = try session.readFingerprint()
        fingerprint = fp
        emit("[EncryptionData] OK :: \(hex(response.bytes))")
        emit("  -> \(fp)")
    } catch {
        emit("[EncryptionData] ✗ \(error)")
        emit("Cannot continue without a fingerprint.")
        return
    }

    // 2. Status. A wireless mouse goes to sleep when idle; its receiver still
    // answers fingerprint/dongle queries but the mouse itself does not reply.
    var online = false
    if let response = basicQuery(.deviceOnline), response.succeeded {
        online = response.bytes[5] == 1
        let addr = Array(response.bytes[6...8]).reversed().map { String(format: "%02X", $0) }.joined()
        emit("  -> online=\(online) addr=\(addr)")
    }
    if !online {
        // Give the mouse a moment in case the user just moved/woke it.
        for attempt in 1...3 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            if let retry = try? session.request(.deviceOnline),
               retry.succeeded,
               retry.bytes[5] == 1 {
                emit("  -> online=true after retry \(attempt)")
                online = true
                break
            }
        }
    }
    guard online else {
        _ = basicQuery(.getDongleVersion)
        emit("")
        emit("Mouse is offline (asleep or not paired with this receiver).")
        emit("Move/click the mouse to wake it, then rerun `vgn-probe probe --raw` promptly.")
        emit("No EEPROM read was attempted; stopping so we do not interpret empty data.")
        exit(2)
    }

    // 3. Direct queries, only while the mouse is awake.
    if let response = basicQuery(.batteryLevel), response.succeeded {
        let level = response.bytes[5]
        let charging = response.bytes[6] == 1
        let voltage = (Int(response.bytes[7]) << 8) | Int(response.bytes[8])
        emit("  -> level=\(level)% charging=\(charging) voltage=\(voltage) mV")
    }
    if let response = basicQuery(.getCurrentConfig), response.succeeded {
        emit("  -> active profile index=\(response.bytes[5])")
    }
    if let response = basicQuery(.readVersionID), response.succeeded {
        let shown = "\(response.bytes[5])" + String(format: "%02x", response.bytes[6])
        emit("  -> version bytes [\(response.bytes[5]), 0x\(String(format: "%02x", response.bytes[6]))] web-hub display=\(shown)")
    }
    if let response = basicQuery(.getDongleVersion), response.succeeded {
        let shown = "\(response.bytes[5])" + String(format: "%02x", response.bytes[6])
        emit("  -> dongle version bytes [\(response.bytes[5]), 0x\(String(format: "%02x", response.bytes[6]))] web-hub display=\(shown)")
    }
    if let response = basicQuery(.getLongRangeMode), response.succeeded {
        emit("  -> long-range mode byte=\(response.bytes[5])")
    }
    if let response = basicQuery(.getDongleRGBBarMode), response.succeeded {
        let b = response.bytes
        emit("  -> dongle RGB bar mode=\(b[5]) color=#\(String(format: "%02X%02X%02X", b[6], b[7], b[8])) speed=\(b[9]) brightness=\(b[10]) time=\(b[11])")
    }

    emit("")
    emit("Reading 256 bytes of EEPROM via ReadFlashData (26 read-only blocks, 10 bytes each)...")
    let (flash, failures) = session.readFlash()
    if !failures.isEmpty {
        emit("Flash read: \(failures.count) failed block(s) at addresses \(failures.map(String.init).joined(separator: ", "))")
        emit("Skipping decoded output because the EEPROM image is incomplete.")
        exit(3)
    }
    emit("Flash read: OK")
    emit("")
    emit("== Decoded configuration (from the web hub's da.updateMouseInfo) ==")
    let config = DragonflyConfig(flash: flash, fingerprint: fingerprint)
    for line in config.summaryLines {
        emit(line)
    }
    emit("")
    if raw {
        emit("== Raw EEPROM 0x0000-0x00FF ==")
        emit(flashDump(flash))
        emit("")
    }
    emit("== Link statistics ==")
    emit("online=\(online), frames received=\(link.receivedFrames), withReportIDPrefix=\(link.reportsWithIDPrefix), withoutReportIDPrefix=\(link.reportsWithoutIDPrefix), droppedNonProtocolReports=\(link.droppedNonProtocolReports)")
    emit("Done. No write command was sent.")
}

let arguments = CommandLine.arguments
let command = arguments.count > 1 ? arguments[1] : "help"

do {
    switch command {
    case "list":
        try runList()
    case "probe":
        try runProbe(raw: arguments.contains("--raw"))
    case "backup":
        try runBackup(directoryPath: arguments.count > 2 ? arguments[2] : nil)
    case "restore":
        guard arguments.count > 2 else {
            throw CLIError.invalidArguments("usage: vgn-probe restore <backup.json> --yes")
        }
        try runRestore(filePath: arguments[2], confirmed: arguments.contains("--yes"))
    case "set":
        try runSet(Array(arguments.dropFirst(2)))
    case "help", "--help", "-h":
        usage()
    default:
        throw CLIError.invalidArguments("unknown command \(command). Run `vgn-probe help`.")
    }
} catch {
    fputs("error: \(String(describing: error))\n", stderr)
    exit(1)
}
