import Foundation
import SwiftUI
import AppKit
import VGNKit

/// One user edit. Values are 0-based internally (stage/index); the UI shows 1-based.
enum VGNEditAction: Sendable {
    case reportRate(Int)
    case dpi(stage: Int, value: Int)
    case dpiColor(stage: Int, rgb: UInt32)
    case activeDPI(index: Int)
    case dpiStageCount(Int)
    case lod(UInt8)
    case sleepTime(UInt8)
    case motionSync(Bool)
    case angle(Bool)
    case ripple(Bool)
    case fps20K(Bool)
    case angleTune(Int)
    case angleTuneState(Bool)
}

struct EditOutcome: Sendable {
    let before: VGNDeviceReading
    let after: VGNDeviceReading
    let backupURL: URL
}

enum VGNStudioBackend {
    private static let ioQueue = DispatchQueue(label: "vgn.studio.hid.serial", qos: .userInitiated)

    private static func run<T>(preferBluetoothStatus: Bool = false, _ body: @escaping (VGNDeviceLink, VGNMouseSession) throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            ioQueue.async {
                do {
                    let link = try VGNDeviceLink(vendorCollectionOnly: true, preferBluetoothStatus: preferBluetoothStatus)
                    let session = VGNMouseSession(link: link)
                    continuation.resume(returning: try body(link, session))
                } catch VGNDeviceError.mouseOffline where VGNDeviceLink.bluetoothDragonflyPresent() {
                    continuation.resume(throwing: HIDProbeError.bluetoothOnly)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    static func read(basedOn current: VGNDeviceReading? = nil, preferBluetoothStatus: Bool = false) async throws -> VGNDeviceReading {
        try await run(preferBluetoothStatus: preferBluetoothStatus) { _, session in
            try MonitorRead.confirmed(initial: {
                if let current { return try session.pollLightState(basedOn: current) }
                return try session.readDevice()
            }, full: {
                // Read the complete page before accepting a recovered connection.
                try session.readDevice()
            })
        }
    }

    static func backup() async throws -> (VGNDeviceReading, URL) {
        try await run { _, session in
            let fresh = try session.readForBackup()
            return (fresh, try VGNBackupStore.save(fresh))
        }
    }

    private static func apply(_ action: VGNEditAction, session: VGNMouseSession, before: VGNDeviceReading) throws {
        switch action {
        case .reportRate(let hz):
            try session.setReportRate(hz, maxRate: before.fingerprint.maxReportRate)
        case .dpi(let stage, let value):
            try session.setDPIRecord(stage: stage, x: value, y: value, sensorType: before.sensorType, dpiMax: before.dpiMax)
        case .dpiColor(let stage, let rgb):
            try session.setDPIColor(stage: stage, rgb: rgb)
        case .activeDPI(let index):
            guard index >= 0, index < before.config.maxDPIStages else {
                throw VGNDeviceError.invalidValue("active DPI index \(index + 1) is outside the enabled \(before.config.maxDPIStages) stage(s)")
            }
            try session.setCurrentDPIIndex(index)
        case .dpiStageCount(let count):
            if count <= before.config.currentDPIIndex {
                try session.setCurrentDPIIndex(count - 1)
            }
            try session.setMaxDPIStages(count)
        case .lod(let raw):
            try session.setLOD(raw, sensorType: before.sensorType)
        case .sleepTime(let raw):
            try session.setSleepTime(raw)
        case .motionSync(let enabled):
            try session.setMotionSync(enabled)
        case .angle(let enabled):
            try session.setAngle(enabled)
        case .ripple(let enabled):
            try session.setRipple(enabled)
        case .fps20K(let enabled):
            try session.setFPS20K(enabled)
        case .angleTune(let value):
            try session.setAngleTune(value)
        case .angleTuneState(let enabled):
            try session.setAngleTuneState(enabled)
        }
    }

    /// Read → validate → back up → write each action (session setters verify
    /// each record!) → read the complete configuration again.
    static func apply(_ actions: [VGNEditAction], expected: VGNDeviceReading) async throws -> EditOutcome {
        try await run { _, session in
            try session.withSafetyBackup(expected: expected) { before, backupURL in
                for action in actions {
                    try apply(action, session: session, before: before)
                }
                let after = actions.isEmpty ? before : try session.readDevice()
                return EditOutcome(before: before, after: after, backupURL: backupURL)
            }
        }
    }
}

@MainActor
final class DeviceViewModel: ObservableObject {
    @Published var reading: VGNDeviceReading?
    @Published var isBusy = false
    @Published var isOffline = false
    @Published var errorMessage: String?
    @Published var statusNote: String?
    @Published var lastBackupPath: String?
    @Published var editingStage: DPIStageTarget?
    @Published private(set) var isLightPolling = false
    @Published var needsInputMonitoring = false
    @Published var selectedTab = 0
    @Published var language: AppLanguage = AppLanguage.stored
    @Published var isAutoReconnecting = false
    @Published var isFlashingFirmware = false
    @Published var firmwareProgress: Double = 0

    var onPolledDPIChange: (() -> Void)? = nil

    private var didStart = false
    private var pollTimer: Timer?
    private var activationObserver: NSObjectProtocol?
    private var lastReconnectAttempt = -Double.infinity
    private var health = ReceiverHealth()
    private var backupFailed = false
    private let wakeObserver = ReceiverWakeObserver()
    @Published private(set) var issue: ConnectionIssue = .interrupted
    private var generation = 0

    @Published private(set) var bluetooth: BluetoothBattery?
    private var batteryRead: Task<Void, Never>?
    private var lastBatteryRead = Date.distantPast
    var isBluetooth: Bool { bluetooth != nil }

    // Do not block HID polling or run pmset for every connectivity check.
    private func refreshBattery(force: Bool) {
        guard isBluetooth, batteryRead == nil,
              force || Date().timeIntervalSince(lastBatteryRead) >= 30 else { return }
        lastBatteryRead = Date()
        batteryRead = Task { [weak self] in
            let percent = await Task.detached(priority: .utility) { BluetoothBattery.read() }.value
            guard !Task.isCancelled, let self, self.isBluetooth else { return }
            self.batteryRead = nil
            self.bluetooth = BluetoothBattery(percent: percent)
        }
    }

    private func clearBluetooth() {
        guard isBluetooth else { return }
        batteryRead?.cancel()
        batteryRead = nil
        lastBatteryRead = .distantPast
        bluetooth = nil
    }

    var statusKey: String {
        switch issue {
        case .sleeping: return "waitingForMouse"
        case .settingsUnavailable: return "settingsPaused"
        case .checking: return "checkingLink"
        case .receiverMissing: return "notConnected"
        case .bluetooth: return "bluetoothOnly"
        case .interrupted: return "offline"
        }
    }
    var showsReconnectProgress: Bool { isAutoReconnecting && !isBluetooth && issue == .interrupted }
    var connectionTitle: String { tr(issue.titleKey) }
    var connectionHint: String { tr(issue.hintKey) }
    var canStartFirmware: Bool {
        editingEnabled && !isLightPolling && reading?.allowsFirmwareUpdate == true
    }

    func setLanguage(_ lang: AppLanguage) {
        language = lang
        AppLanguage.stored = lang
    }

    func tr(_ key: String) -> String { L10n.text(key, lang: language) }
    func tr(_ key: String, _ args: CVarArg...) -> String {
        String(format: L10n.text(key, lang: language), arguments: args)
    }

    var isOfflineLikeState: Bool { !isBluetooth && (reading == nil || isOffline) }

    var editingEnabled: Bool {
        !isBluetooth && reading?.supportsVerifiedWrites == true && !isBusy && !isOffline && !needsInputMonitoring && !isFlashingFirmware
    }

    var currentDPI: Int? {
        guard let r = reading else { return nil }
        let index = r.config.currentDPIIndex
        guard index >= 0, index < r.config.dpis.count else { return nil }
        return r.config.dpis[index].x ?? r.config.dpis[index].y
    }

    var menuBarText: String {
        if let bluetooth { return bluetooth.percent == nil ? "BT" : bluetooth.display }
        if isOffline || needsInputMonitoring { return "VGN" }
        if let currentDPI { return "\(currentDPI)" }
        return "VGN"
    }

    var lodDisplayText: String {
        guard let reading else { return "—" }
        return reading.lodChoices.first(where: { $0.value == reading.config.lodRaw })?.label ?? "\(reading.config.lodRaw)"
    }

    /// Enabled DPI stages for quick switching (index, DPI, colour).
    var quickDPIStages: [(index: Int, dpi: Int, color: UInt32)] {
        guard let r = reading else { return [] }
        let count = min(max(r.config.maxDPIStages, 1), min(8, r.config.dpis.count))
        return (0..<count).map { i in
            let slot = r.config.dpis[i]
            return (i, slot.x ?? slot.y ?? 0, slot.color)
        }
    }

    nonisolated static func nextDPIIndex(current: Int, direction: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let raw = (current + direction) % count
        return raw < 0 ? raw + count : raw
    }

    func start() {
        guard !didStart else { return }
        didStart = true
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleAppBecameActive()
            }
        }
        startLightPollingTimer()
        refresh()
    }

    deinit {
        pollTimer?.invalidate()
        if let activationObserver { NotificationCenter.default.removeObserver(activationObserver) }
    }

    private func handleAppBecameActive() {
        guard needsInputMonitoring, !isBusy else { return }
        if isHIDListenAccessGranted() {
            refresh()
        }
    }

    func openInputMonitoringSettings() {
        _ = requestHIDListenAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    func relaunchApp() {
        let bundlePath = Bundle.main.bundlePath
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 0.6; /usr/bin/open \"$1\"", "_", bundlePath]
        do {
            try task.run()
        } catch {
            // Even if spawn fails, still terminate cleanly so the user can reopen.
        }
        NSApp.terminate(nil)
    }

    private func startLightPollingTimer() {
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tickMonitor()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    func refreshFromMenu() {
        if isBluetooth { refreshBattery(force: false) }
        else if reading == nil || isOffline { refresh() }
        else { monitor(light: true) }
    }

    private func tickMonitor() {
        guard !needsInputMonitoring, !isBusy, !isFlashingFirmware else { return }
        if reading == nil || isOffline {
            let interval: Double = isBluetooth ? 3 : (issue == .sleeping || issue == .receiverMissing ? 2 : 0.9)
            guard ProcessInfo.processInfo.systemUptime - lastReconnectAttempt >= interval else { return }
            monitor(light: false)
        } else {
            monitor(light: true)
        }
    }

    private func monitor(light: Bool) {
        guard !isLightPolling, !isAutoReconnecting, !isBusy,
              !needsInputMonitoring, !isFlashingFirmware else { return }
        if !light { lastReconnectAttempt = ProcessInfo.processInfo.systemUptime }
        isLightPolling = light
        isAutoReconnecting = !light
        let request = generation
        let previous = light ? reading : nil
        Task {
            defer {
                isLightPolling = false
                isAutoReconnecting = false
            }
            do {
                let result = try await VGNStudioBackend.read(basedOn: previous, preferBluetoothStatus: isBluetooth)
                guard request == generation, !isFlashingFirmware else { return }
                let oldDPI = currentDPI
                let recovering = isOffline || reading == nil
                let previousIssue = issue
                accept(result)
                if recovering {
                    statusNote = backupFailed ? tr("backupRetry") :
                        (previousIssue == .checking ? tr("statusMonitor") : tr("settingsUpdated"))
                    backupFailed = false
                    errorMessage = nil
                } else if let oldDPI, let currentDPI, oldDPI != currentDPI {
                    onPolledDPIChange?()
                }
            } catch {
                guard request == generation, !isFlashingFirmware else { return }
                handleReadFailure(error)
                refreshBattery(force: false)
            }
        }
    }

    func accept(_ fresh: VGNDeviceReading) {
        endRecovery()
        clearBluetooth()
        if reading?.productID != fresh.productID { editingStage = nil }
        reading = fresh
        isOffline = false
        needsInputMonitoring = false
    }

    func refresh() { loadSnapshot(save: false) }
    func saveSnapshot() { loadSnapshot(save: true) }

    private func loadSnapshot(save: Bool) {
        guard !isBusy, !isFlashingFirmware, !save || editingEnabled else { return }
        // An earlier poll may finish after this explicit request. Its result
        // must not replace the new data or put the UI back into offline mode.
        generation += 1
        backupFailed = false
        isBusy = true
        errorMessage = nil
        statusNote = tr("readingState")
        Task {
            defer { isBusy = false }
            do {
                if save {
                    let (result, url) = try await VGNStudioBackend.backup()
                    accept(result)
                    lastBackupPath = url.path
                    statusNote = tr("backupSaved")
                } else {
                    let result = try await VGNStudioBackend.read()
                    accept(result)
                    statusNote = tr("statusConnectedAt", Self.timeFormatter.string(from: result.readAt))
                }
            } catch {
                handleReadFailure(error)
                backupFailed = save && isOffline
                refreshBattery(force: true)
            }
        }
    }

    func stepActiveDPI(by direction: Int) {
        guard let r = reading else { return }
        let count = min(max(r.config.maxDPIStages, 1), 8)
        setActiveDPI(Self.nextDPIIndex(current: r.config.currentDPIIndex, direction: direction, count: count))
    }

    func perform(_ actions: [VGNEditAction], title: String) {
        guard editingEnabled, let expected = reading, !actions.isEmpty else { return }
        generation += 1
        backupFailed = false
        isBusy = true
        errorMessage = nil
        let dpiBeforeWrite = currentDPI
        statusNote = String(format: tr("statusApplyingFmt"), title)
        Task {
            do {
                let outcome = try await VGNStudioBackend.apply(actions, expected: expected)
                self.accept(outcome.after)
                self.lastBackupPath = outcome.backupURL.path
                self.errorMessage = nil
                self.statusNote = String(format: self.tr("statusAppliedFmt"), title)
                if let beforeDPI = dpiBeforeWrite, let afterDPI = self.currentDPI, beforeDPI != afterDPI {
                    self.onPolledDPIChange?()
                }
            } catch {
                // Some write may have happened before the error. Keep the UI
                // honest: best-effort reload the actual state.
                self.handleReadFailure(error)
                if !needsInputMonitoring {
                    do {
                        accept(try await VGNStudioBackend.read())
                        statusNote = tr("writeNotConfirmed")
                        errorMessage = Self.message(for: error)
                    } catch { handleReadFailure(error) }
                }
            }
            self.isBusy = false
        }
    }

    private func endRecovery() {
        wakeObserver.stop()
        health = ReceiverHealth()
        lastReconnectAttempt = -Double.infinity
    }

    func receiverInput(at now: TimeInterval) {
        guard isOffline, issue == .checking || issue == .sleeping ||
                issue == .interrupted || issue == .settingsUnavailable else { return }
        health.activity(at: now)
        if issue != .settingsUnavailable {
            issue = .settingsUnavailable
            // Input proves pointer activity only. Wait for a fresh full
            // configuration before allowing edits or showing live DPI.
            monitor(light: false)
        }
    }

    func handleReadFailure(_ error: Error, now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        guard let reason = ConnectionIssue.classify(error),
              reason == .sleeping || reason == .interrupted,
              reading == nil || reading?.productID == 0x1A05 else {
            handle(error)
            return
        }
        clearBluetooth()
        issue = health.failure(reason, at: now)
        isOffline = true
        errorMessage = nil
        statusNote = nil
        if issue != .checking { editingStage = nil }
        if didStart {
            wakeObserver.start { [weak self] in
                self?.receiverInput(at: ProcessInfo.processInfo.systemUptime)
            }
        }
    }

    func handle(_ error: Error) {
        endRecovery()
        if ConnectionIssue.classify(error) == .bluetooth {
            issue = .bluetooth
            reading = nil
            editingStage = nil
            needsInputMonitoring = false
            isOffline = false
            errorMessage = nil
            statusNote = nil
            if bluetooth == nil { bluetooth = BluetoothBattery() }
            return
        }
        clearBluetooth()
        if (error as? HIDProbeError)?.isNotPermittedError == true {
            needsInputMonitoring = true
            isOffline = false
            reading = nil
            editingStage = nil
            errorMessage = tr("permBannerBody")
            statusNote = tr("permNeedStatus")
        } else if let reason = ConnectionIssue.classify(error) {
            issue = reason
            isOffline = true
            editingStage = nil
            errorMessage = nil
            statusNote = connectionTitle
            // A detached receiver or a different transport invalidates even
            // the cached device identity. Keep sleep data visibly read-only.
            if reason == .receiverMissing { reading = nil }
        } else {
            errorMessage = Self.message(for: error)
            statusNote = nil
        }
    }

    private static func message(for error: Error) -> String {
        if let e = error as? VGNDeviceError { return e.description }
        if let e = error as? HIDProbeError { return e.description }
        if let e = error as? VGNProtocolError { return e.description }
        if let e = error as? VGNBackupError { return e.description }
        return String(describing: error)
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_TW")
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    // MARK: Convenience actions from the UI

    func setReportRate(_ hz: Int) {
        guard let current = reading?.config.reportRateHz, current != hz else { return }
        perform([.reportRate(hz)], title: String(format: tr("opReportRateFmt"), hz))
    }

    func setLOD(_ raw: UInt8) {
        guard let current = reading?.config.lodRaw, current != raw else { return }
        perform([.lod(raw)], title: "LOD \(raw) mm")
    }

    func setSleepTime(_ raw: UInt8) {
        guard let current = reading?.config.sleepTimeRaw, current != raw else { return }
        let label = reading?.sleepTimeChoices.first(where: { $0.value == raw })?.label ?? "\(raw)"
        perform([.sleepTime(raw)], title: String(format: tr("opSleepFmt"), label))
    }

    func setMotionSync(_ on: Bool) {
        guard let current = reading?.config.motionSync, current != on else { return }
        perform([.motionSync(on)], title: String(format: tr("opToggleFmt"), "Motion Sync", tr(on ? "onState" : "offState")))
    }

    func setAngle(_ on: Bool) {
        guard let current = reading?.config.angle, current != on else { return }
        perform([.angle(on)], title: String(format: tr("opToggleFmt"), "Angle Correction", tr(on ? "onState" : "offState")))
    }

    func setRipple(_ on: Bool) {
        guard let current = reading?.config.ripple, current != on else { return }
        perform([.ripple(on)], title: String(format: tr("opToggleFmt"), "Ripple Control", tr(on ? "onState" : "offState")))
    }

    func setFPS20K(_ on: Bool) {
        let target: UInt8 = on ? 1 : 0
        guard let current = reading?.config.fps20k, current != target else { return }
        perform([.fps20K(on)], title: String(format: tr("opToggleFmt"), "FPS 20K", tr(on ? "onState" : "offState")))
    }

    func setAngleTuneState(_ on: Bool) {
        let target: UInt8 = on ? 1 : 0
        guard let current = reading?.config.angleTuneState, current != target else { return }
        perform([.angleTuneState(on)], title: String(format: tr("opToggleFmt"), "Angle Tune", tr(on ? "onState" : "offState")))
    }

    func setAngleTune(_ value: Int) {
        guard let current = reading?.config.angleTune, current != value else { return }
        perform([.angleTune(value)], title: "Angle Tune \(value)")
    }

    func setActiveDPI(_ index: Int) {
        guard let current = reading?.config.currentDPIIndex, current != index else { return }
        perform([.activeDPI(index: index)], title: String(format: tr("opActiveDPIFmt"), index + 1))
    }

    func setStageCount(_ count: Int) {
        guard let current = reading?.config.maxDPIStages, current != count else { return }
        perform([.dpiStageCount(count)], title: String(format: tr("opStageCountFmt"), count))
    }

    /// `value` and `rgb` are the values showing in the sheet. Only changed
    /// records are sent; the colour write is skipped when unchanged.
    func applyDPIEdit(stage: Int, value: Int, rgb: UInt32) {
        guard editingEnabled, let reading, (0..<reading.config.maxDPIStages).contains(stage), reading.config.dpis.indices.contains(stage) else { return }
        let current = reading.config.dpis[stage]
        var actions: [VGNEditAction] = []
        if current.x != value || current.y != value {
            actions.append(.dpi(stage: stage, value: value))
        }
        if current.color != rgb {
            actions.append(.dpiColor(stage: stage, rgb: rgb))
        }
        guard !actions.isEmpty else { return }
        perform(actions, title: String(format: tr("opDPISheetFmt"), stage + 1))
    }

    /// Add a new DPI stage (up to 8 hardware stages) with a sensible default
    /// DPI (2× last active stage snapped to representable steps) and fresh color.
    func addDPIStage() {
        guard let r = reading, editingEnabled else { return }
        let count = r.config.maxDPIStages
        guard count < 8 else { return }
        let lastDPI = quickDPIStages.last?.dpi ?? 1600
        let desired = min(r.dpiMax > 0 ? r.dpiMax : 36_000, max(200, lastDPI * 2))
        let valid = r.validDPIValues
        let chosen = valid.min(by: { abs($0 - desired) < abs($1 - desired) }) ?? lastDPI
        let palette: [UInt32] = [0xFF3B30, 0xFF9500, 0x34C759, 0x32ADE6, 0xAF52DE, 0xFF2D55, 0x5856D6, 0xFFCC00]
        let color = palette[count % palette.count]
        perform([
            .dpi(stage: count, value: chosen),
            .dpiColor(stage: count, rgb: color),
            .dpiStageCount(count + 1),
        ], title: "\(tr("addStageBtn")) (\(chosen))")
    }

    func removeLastDPIStage() {
        guard let r = reading, editingEnabled else { return }
        let count = r.config.maxDPIStages
        guard count > 1 else { return }
        perform([.dpiStageCount(count - 1)], title: "\(tr("removeStageBtn")) (\(count - 1))")
    }
}
