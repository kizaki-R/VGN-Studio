import Foundation
import Testing
@testable import VGNKit
@testable import VGNStudio

@Suite struct ConnectionTests {
    @Test func transientReadRequiresOneFreshSnapshot() throws {
        for failure: Error in [HIDProbeError.timeout(command: 3, seconds: 0.5),
                               VGNDeviceError.mouseOffline, VGNDeviceError.flashReadFailed([20])] {
            var events = [String]()
            let value: Int = try MonitorRead.confirmed(initial: {
                events.append("read")
                throw failure
            }, full: { events.append("full"); return 17 }, delay: { events.append("delay") })
            #expect(value == 17)
            #expect(events == ["read", "delay", "full"])
        }
    }

    @Test func noRetryForDetachOrWriteFailure() {
        for failure: Error in [HIDProbeError.deviceNotFound, HIDProbeError.bluetoothOnly,
                               VGNDeviceError.verificationFailed(field: "dpi", expected: [1], actual: [2])] {
            var calls = 0
            #expect(throws: (any Error).self) {
                try MonitorRead.confirmed(initial: { throw failure }, full: { calls += 1 }, delay: { calls += 1 })
            }
            #expect(calls == 0)
        }
    }

    @Test func persistentErrorIsNotHidden() {
        var calls = 0
        do {
            try MonitorRead.confirmed(initial: { throw VGNDeviceError.mouseOffline },
                                      full: { calls += 1; throw HIDProbeError.deviceNotFound }, delay: {})
            Issue.record("Expected disconnect")
        } catch {
            #expect(ConnectionIssue.classify(error) == .receiverMissing)
        }
        #expect(calls == 1)
    }

    private func sample(_ pid: Int = 0x1A05, type: UInt8 = 5) -> VGNDeviceReading {
        let fp = VGNFingerprint(cid: 118, mid: 43, type: type)
        return VGNDeviceReading(fingerprint: fp, productID: pid, productString: "Test",
                                batteryPercent: nil, charging: nil, batteryMillivolts: nil,
                                profileIndex: 0, deviceVersion: nil, dongleVersion: nil, longRangeMode: nil,
                                config: DragonflyConfig(flash: Array(repeating: 0, count: 4096), fingerprint: fp),
                                readAt: Date())
    }

    @MainActor @Test func offlineAndDetachedBlockEdits() {
        let model = DeviceViewModel()
        model.reading = sample()
        #expect(model.editingEnabled)
        model.editingStage = DPIStageTarget(id: 0)
        model.handle(VGNDeviceError.mouseOffline)
        #expect(model.issue == .sleeping)
        #expect(model.reading != nil)
        #expect(model.editingStage == nil)
        #expect(!model.editingEnabled)
        model.perform([.reportRate(2000)], title: "offline")
        #expect(!model.isBusy)
        model.handle(HIDProbeError.deviceNotFound)
        #expect(model.reading == nil)
        #expect(model.issue == .receiverMissing)
        model.handle(HIDProbeError.bluetoothOnly)
        #expect(model.issue == .bluetooth)
        #expect(!model.editingEnabled)
    }

    @MainActor @Test func firmwareRequiresBothWiredFingerprintAndPID() {
        let model = DeviceViewModel()
        for reading in [sample(), sample(0x1005, type: 5), sample(0x1A05, type: 3), sample(0xFFFF, type: 3)] {
            model.reading = reading
            #expect(!model.canStartFirmware)
        }
        model.reading = sample(0x1005, type: 3)
        #expect(model.canStartFirmware)
        model.isFlashingFirmware = true
        #expect(!model.editingEnabled)
        #expect(!model.canStartFirmware)
        model.isFlashingFirmware = false
        model.isOffline = true
        #expect(!model.canStartFirmware)
    }

    @Test func hexColorAcceptsOnlyExactRGB() {
        #expect(DPIEditDraft.parseHex(" #00a8fF ") == 0x00A8FF)
        #expect(DPIEditDraft.parseHex("ff0000") == 0xFF0000)
        for text in ["", "#FFF", "##CCDDEE", "ZZ0000", "#FFFFFFFF", "+12345"] {
            #expect(DPIEditDraft.parseHex(text) == nil)
        }
    }
}

extension ConnectionTests {
    @Test func batteryMatchesOneExactAccessoryOnly() {
        let row = " -Dragonfly 3 Master (id=17)\t80%; "
        #expect(BluetoothBattery.parse(" -InternalBattery 99%;\n" + row) == 80)
        #expect(BluetoothBattery.parse(" -Dragonfly 3 Master\t0%;") == 0)
        #expect(BluetoothBattery.parse(" -Dragonfly 3 Master (id=88) 100%;") == 100)
        for invalid in ["", " -Other 90%;", " -Dragonfly 3 Master+ 90%;",
                        " -Dragonfly 3 Master (id=17) 105%;", " -Dragonfly 3 Master (id=17) unknown",
                        row + "\n" + row] {
            #expect(BluetoothBattery.parse(invalid) == nil)
        }
        #expect(BluetoothBattery().display == "—")
    }

    @MainActor @Test func bluetoothIsOnlineButCannotEditOrShowOldDPI() {
        let model = DeviceViewModel()
        model.accept(sample())
        model.editingStage = DPIStageTarget(id: 1)
        model.handle(HIDProbeError.bluetoothOnly)
        #expect(model.isBluetooth && !model.isOfflineLikeState)
        #expect(model.currentDPI == nil && model.quickDPIStages.isEmpty)
        #expect(model.menuBarText == "BT")
        #expect(model.editingStage == nil)
        #expect(!model.canStartFirmware && !model.editingEnabled)
        model.saveSnapshot()
        model.perform([.activeDPI(index: 1)], title: "test")
        #expect(!model.isBusy)
        model.accept(sample(0x1005, type: 3))
        #expect(!model.isBluetooth && model.editingEnabled)
        model.handle(HIDProbeError.bluetoothOnly)
        model.handle(HIDProbeError.deviceNotFound)
        #expect(!model.isBluetooth && model.isOfflineLikeState)
    }

    @Test func distinguishesMotionAndAuxiliaryReportsWithOrWithoutIDPrefix() {
        var counts = BluetoothActivity()
        for (id, bytes): (UInt32, [UInt8]) in [
            (4, [4, 0, 1, 0, 0, 0, 0, 0]), (4, [0, 0, 0, 0, 1, 0, 0]),
            (4, [1, 0, 0, 0, 0, 0, 0]), (4, [0, 0, 0, 0, 0, 1, 0]),
            (4, [0, 0, 0, 0, 0, 0, 0]), (4, []), (6, [6, 3]), (1, [1, 0])
        ] {
            bytes.withUnsafeBufferPointer { counts.receive(id: id, bytes: $0) }
        }
        #expect(counts == BluetoothActivity(motion: 2, buttons: 2, empty: 1, other: 3))
    }
}

extension ConnectionTests {
    @Test func requireSeparatePollsToConfirmSleep() {
        var state = ReceiverHealth()
        #expect(state.failure(.sleeping, at: 0) == .checking)
        #expect(state.failure(.sleeping, at: 0.15) == .checking)
        #expect(state.failure(.sleeping, at: 2.1) == .sleeping)
        state.activity(at: 2.2)
        #expect(state.failure(.sleeping, at: 3) == .settingsUnavailable)
        #expect(state.failure(.sleeping, at: 5) == .sleeping)
        #expect(state.failure(.receiverMissing, at: 6) == .receiverMissing)
        #expect(state.failure(.sleeping, at: 6.1) == .checking)
    }

    @Test func timeoutsCannotAloneEstablishSleep() {
        var state = ReceiverHealth()
        #expect(state.failure(.interrupted, at: 0) == .checking)
        #expect(state.failure(.interrupted, at: 3) == .interrupted)
        #expect(state.failure(.sleeping, at: 4) == .interrupted)
        #expect(state.failure(.bluetooth, at: 5) == .bluetooth)
    }

    @MainActor @Test func briefFailureLocksWritesUntilFullReadAndKeepsDraft() {
        let model = DeviceViewModel()
        let current = sample()
        model.accept(current)
        model.editingStage = DPIStageTarget(id: 0)
        model.handleReadFailure(VGNDeviceError.flashReadFailed([80]), now: 0)
        #expect(model.issue == .checking && !model.editingEnabled)
        #expect(model.editingStage != nil)
        #expect(!model.showsReconnectProgress)
        model.accept(current)
        #expect(model.editingEnabled)
        model.handleReadFailure(VGNDeviceError.mouseOffline, now: 10)
        #expect(model.issue == .checking)
        model.handleReadFailure(VGNDeviceError.mouseOffline, now: 13)
        #expect(model.issue == .sleeping && model.editingStage == nil)
        model.isBusy = true // suppress hardware access while simulating pointer input
        model.receiverInput(at: 14)
        model.isBusy = false
        #expect(model.issue == .settingsUnavailable)
        #expect(!model.editingEnabled && !model.canStartFirmware)
        model.handleReadFailure(HIDProbeError.deviceNotFound, now: 15)
        #expect(model.reading == nil && model.issue == .receiverMissing)
    }
}

extension ConnectionTests {
    @MainActor @Test func bluetoothAndSleepNeverReuseAnEditableSnapshot() {
        let model = DeviceViewModel()
        model.accept(sample())
        model.handle(HIDProbeError.bluetoothOnly)
        model.saveSnapshot()
        model.stepActiveDPI(by: 1)
        #expect(!model.isBusy && !model.editingEnabled && model.reading == nil)
        model.handle(HIDProbeError.deviceNotFound)
        model.accept(sample())
        #expect(model.editingEnabled && !model.isBluetooth)
        model.handleReadFailure(VGNDeviceError.mouseOffline, now: 1)
        model.handleReadFailure(VGNDeviceError.mouseOffline, now: 4)
        #expect(model.issue == .sleeping && !model.editingEnabled)
        model.accept(sample())
        #expect(model.editingEnabled && !model.isOffline)
    }
}
