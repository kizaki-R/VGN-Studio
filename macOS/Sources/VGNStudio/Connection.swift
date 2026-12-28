import Foundation
import IOKit.hid
import VGNKit

enum ConnectionIssue: Equatable {
    case receiverMissing, bluetooth, sleeping, interrupted, checking, settingsUnavailable

    static func classify(_ error: Error) -> Self? {
        if let hid = error as? HIDProbeError {
            if hid.isNotPermittedError { return nil }
            switch hid {
            case .deviceNotFound: return .receiverMissing
            case .bluetoothOnly: return .bluetooth
            default: return .interrupted
            }
        }
        if let device = error as? VGNDeviceError {
            switch device {
            case .mouseOffline: return .sleeping
            case .deviceRejected, .flashReadFailed, .fingerprintFailed: return .interrupted
            default: return nil
            }
        }
        return error is VGNProtocolError ? .interrupted : nil
    }

    var titleKey: String {
        switch self {
        case .receiverMissing: return "receiverMissing"
        case .bluetooth: return "bluetoothOnly"
        case .sleeping: return "mouseSleeping"
        case .interrupted: return "linkInterrupted"
        case .checking: return "checkingLink"
        case .settingsUnavailable: return "pointerWorking"
        }
    }

    var hintKey: String {
        switch self {
        case .receiverMissing: return "receiverHint"
        case .bluetooth: return "bluetoothHint"
        case .sleeping: return "wakeHint"
        case .interrupted: return "retryHint"
        case .checking, .settingsUnavailable: return "refreshSettingsHint"
        }
    }
}

/// One delayed confirmation for a missed radio reply. A failed light poll
/// always recovers from a fresh snapshot, never a partially cached prefix.
/// Only read operations use this policy. There is no retry of a write.
enum MonitorRead {
    static func confirmed<T>(initial: () throws -> T, full: () throws -> T,
                             delay: () -> Void = { Thread.sleep(forTimeInterval: 0.15) }) throws -> T {
        do { return try initial() }
        catch {
            switch ConnectionIssue.classify(error) {
            case .interrupted, .sleeping:
                delay()
                return try full()
            default: throw error
            }
        }
    }
}

/// Confirm across separate polls, not two packets in one burst.
struct ReceiverHealth {
    private var firstFailure: TimeInterval?
    private var lastActivity: TimeInterval?
    private var lastFailure: ConnectionIssue?
    private var consecutive = 0

    mutating func activity(at now: TimeInterval) {
        lastActivity = now
    }

    mutating func failure(_ reason: ConnectionIssue, at now: TimeInterval) -> ConnectionIssue {
        guard reason == .sleeping || reason == .interrupted else {
            self = ReceiverHealth()
            return reason
        }
        if firstFailure == nil { firstFailure = now }
        consecutive = lastFailure == reason ? consecutive + 1 : 1
        lastFailure = reason
        if let lastActivity, now - lastActivity < 2.5 { return .settingsUnavailable }
        guard let firstFailure, now - firstFailure >= 2 else { return .checking }
        return reason == .sleeping && consecutive >= 2 ? .sleeping : .interrupted
    }
}

/// Only observe the receiver's mouse collection during a control-channel
/// failure. No input bytes are inspected or stored. All callbacks run on main.
final class ReceiverWakeObserver {
    private var manager: IOHIDManager?
    private var signal: (() -> Void)?
    private var lastSignal = -Double.infinity

    func start(signal: @escaping () -> Void) {
        guard manager == nil, isHIDListenAccessGranted() else { return }
        let m = IOHIDManagerCreate(nil, 0)
        let filter = [kIOHIDVendorIDKey as String: vgnVendorID,
                      kIOHIDProductIDKey as String: 0x1A05,
                      kIOHIDPrimaryUsagePageKey as String: 1,
                      kIOHIDPrimaryUsageKey as String: 2]
        IOHIDManagerSetDeviceMatching(m, filter as CFDictionary)
        guard (IOHIDManagerCopyDevices(m) as? Set<IOHIDDevice>)?.count == 1,
              IOHIDManagerOpen(m, 0) == kIOReturnSuccess else { return }
        manager = m
        self.signal = signal
        IOHIDManagerRegisterInputReportCallback(m, { context, result, _, type, _, _, count in
            guard let context, result == kIOReturnSuccess, type == kIOHIDReportTypeInput, count > 0 else { return }
            let owner = Unmanaged<ReceiverWakeObserver>.fromOpaque(context).takeUnretainedValue()
            let now = ProcessInfo.processInfo.systemUptime
            guard now - owner.lastSignal >= 0.5 else { return }
            owner.lastSignal = now
            owner.signal?()
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDManagerScheduleWithRunLoop(m, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    }

    func stop() {
        guard let manager else { return }
        signal = nil
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDManagerRegisterInputReportCallback(manager, nil, nil)
        IOHIDManagerClose(manager, 0)
        self.manager = nil
        lastSignal = -Double.infinity
    }

    deinit { stop() }
}
