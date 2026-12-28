import Foundation
import Testing
@testable import VGNKit

private final class FaultyReceiver: VGNTransport {
    let productID = 0x1A05
    let productString = "Test"
    var count = 0
    var timeOut = false
    func transfer(_ frame: [UInt8], timeout: Double, match: (([UInt8]) -> Bool)) throws -> [UInt8] {
        count += 1
        if timeOut { throw HIDProbeError.timeout(command: frame[0], seconds: timeout) }
        var bytes = frame
        bytes[4] = 1
        return bytes
    }
}

@Suite struct ReceiverReadTests {
    @Test func truncatedPageStopsAtFirstInvalidBlock() {
        let link = FaultyReceiver()
        let page = VGNMouseSession(transport: link).readFlash(stopOnError: true)
        #expect(page.failedAddresses == [0])
        #expect(link.count == 1)
    }

    @Test func timeoutsDoNotTriggerAnother25Requests() {
        let link = FaultyReceiver()
        link.timeOut = true
        let page = VGNMouseSession(transport: link).readFlash(stopOnError: true)
        #expect(page.failedAddresses == [0])
        #expect(link.count == 2)
    }
}

private final class ZeroReplyReceiver: VGNTransport {
    let productID = 0x1A05
    let productString = "Dragonfly 3 Master+"
    let base: VirtualVGNDevice
    var timeoutOnce: Int?
    var mutate: ((UInt8, inout [UInt8]) -> Void)?
    var echoOnline = false
    var loseWriteAck = false
    var partialOnce = false
    var changeOnSecondPage = false
    var dropOnce: Set<Int> = []
    var dropAlways: Set<Int> = []
    init() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("fixtures/dragonfly3-master-synthetic-0x100.hex")
        base = VirtualVGNDevice(flash: try #require(VGNBackup.bytes(fromHex: String(contentsOf: url, encoding: .utf8))))
    }

    func transfer(_ frame: [UInt8], timeout: TimeInterval, match: (([UInt8]) -> Bool)) throws -> [UInt8] {
        var reply = try base.transfer(frame, timeout: timeout, match: match)
        if frame[0] == 3 && echoOnline { return frame }
        if frame[0] == 7 && loseWriteAck { throw HIDProbeError.timeout(command: 7, seconds: 0) }
        if frame[0] == 8 {
            let address = Int(frame[3])
            if address == timeoutOnce {
                timeoutOnce = nil
                throw HIDProbeError.timeout(command: 8, seconds: 0)
            }
            if address == 180 && partialOnce {
                partialOnce = false
                for i in 6..<15 { reply[i] = 0 }
            }
            if address == 210 && changeOnSecondPage && base.frames(opcode: 8).count > 26 {
                reply[8] ^= 1
            }
            if dropAlways.contains(address) || dropOnce.remove(address) != nil {
                for i in 0..<Int(frame[4]) { reply[5+i] = 0 }
            }
        }
        mutate?(frame[0], &reply)
        return reply
    }
}

extension ReceiverReadTests {
    @Test func recoverTransientZeroBlocksWithoutReplayingWrites() throws {
        for offsets: Set<Int> in [[180, 210], [0, 30, 110, 160, 170], [250]] {
            let link = try ZeroReplyReceiver()
            link.dropOnce = offsets
            let reading = try VGNMouseSession(transport: link).readDevice()
            #expect(reading.flash.prefix(256) == link.base.flash.prefix(256))
            #expect(link.base.frames(opcode: 8).count == 26 + offsets.count)
            #expect(link.base.frames(opcode: 7).isEmpty)
        }
    }

    @Test func rejectCorruptPageBeforeRestoreOrDisplay() throws {
        let link = try ZeroReplyReceiver()
        let session = VGNMouseSession(transport: link)
        let before = try session.readDevice()
        link.dropAlways = [0]
        #expect(throws: VGNDeviceError.self) { try session.pollLightState(basedOn: before) }
        link.dropAlways = [210]
        #expect(throws: VGNDeviceError.self) { try session.readDevice() }
        var corrupt = before.flash
        for i in 210..<220 { corrupt[i] = 0 }
        #expect(throws: VGNDeviceError.self) { try session.restoreFlashPage(corrupt) }
        #expect(link.base.frames(opcode: 7).isEmpty)
    }
}

extension ReceiverReadTests {
    @Test func partialBlockAndZeroBlockInSameSnapshot() throws {
        let link = try ZeroReplyReceiver()
        link.partialOnce = true
        link.dropOnce = [210]
        let reading = try VGNMouseSession(transport: link).readForBackup()
        #expect(reading.flash.prefix(256) == link.base.flash.prefix(256))
        #expect(link.base.frames(opcode: 8).count == 54)
    }

    @Test func disagreeingSnapshotsAbortBeforeBackupOrWrite() throws {
        let link = try ZeroReplyReceiver()
        link.changeOnSecondPage = true
        #expect(throws: VGNDeviceError.self) { try VGNMouseSession(transport: link).readForBackup() }
        #expect(link.base.frames(opcode: 7).isEmpty)
    }
}

extension ReceiverReadTests {
    @Test func timeoutDuringBackupOnlyRetriesAffectedBlock() throws {
        let link = try ZeroReplyReceiver()
        link.timeoutOnce = 80
        let reading = try VGNMouseSession(transport: link).readForBackup()
        let reads = link.base.frames(opcode: 8)
        #expect(reads.count == 53)
        #expect(reads[8] == reads[9])
        #expect(reading.flash.prefix(256) == link.base.flash.prefix(256))
        #expect(link.base.frames(opcode: 7).isEmpty)
    }

    @Test func timeoutDuringLightReadKeepsCurrentStage() throws {
        let link = try ZeroReplyReceiver()
        let session = VGNMouseSession(transport: link)
        let original = try session.readDevice()
        link.timeoutOnce = 10
        let next = try session.pollLightState(basedOn: original)
        #expect(next.flash == original.flash)
        #expect(link.base.frames(opcode: 8).count == 29)
    }

    @Test func lostWriteAcknowledgementMustNotReplayWrite() throws {
        let link = try ZeroReplyReceiver()
        link.loseWriteAck = true
        #expect(throws: HIDProbeError.self) { try VGNMouseSession(transport: link).setCurrentDPIIndex(1) }
        #expect(link.base.frames(opcode: 7).count == 1)
    }

    @Test func echoedQueryIsNotAValidOfflineReply() throws {
        let link = try ZeroReplyReceiver()
        link.echoOnline = true
        #expect(throws: VGNProtocolError.self) { try VGNMouseSession(transport: link).readDevice() }
        #expect(link.base.frames(opcode: 8).isEmpty)
    }
}

extension ReceiverReadTests {
    @Test func syntheticPageHasCompleteBlocksAndPairedFields() throws {
        let link = try ZeroReplyReceiver()
        let page = Array(link.base.flash.prefix(256))
        #expect(MasterPage.valid(page))
        #expect(MasterPage.suspectBlocks(page).isEmpty)
        #expect(!MasterPage.valid(Array(page.dropLast())))
        for address in [0, 2, 4, 10, 181, 183, 185] {
            #expect(page[address] &+ page[address + 1] == 0x55)
            var broken = page
            broken[address + 1] ^= 1
            #expect(!MasterPage.valid(broken))
        }
    }

    @Test func completeReadTwiceForBothTransports() throws {
        let original = try ZeroReplyReceiver().base.flash
        for pid in [0x1005, 0x1A05] {
            let device = VirtualVGNDevice(flash: original, productID: pid)
            let backup = try VGNMouseSession(transport: device).readForBackup()
            let addresses = Array(stride(from: 0, to: 256, by: 10))
            #expect(device.frames(opcode: 8).map { Int($0[3]) } == addresses + addresses)
            #expect(backup.flash.prefix(256) == original.prefix(256))
            #expect(device.frames(opcode: 7).isEmpty)
        }
    }

    @Test func allZeroAndPersistentPartialPageFailClosed() throws {
        for offset in [nil, 181, 183, 185] as [Int?] {
            let link = try ZeroReplyReceiver()
            if let offset { link.base.flash[offset + 1] ^= 1 }
            else { link.base.flash = Array(repeating: 0, count: 4096) }
            #expect(throws: VGNDeviceError.self) { try VGNMouseSession(transport: link).readForBackup() }
            #expect(link.base.frames(opcode: 8).count == (offset == nil ? 26 : 27))
            #expect(link.base.frames(opcode: 7).isEmpty)
        }
    }

    @Test func malformedFramesCannotAuthorizeBackup() throws {
        for command: UInt8 in [1, 3, 8, 14] {
            let link = try ZeroReplyReceiver()
            link.mutate = { op, frame in if op == command { frame = [] } }
            #expect(throws: (any Error).self) { try VGNMouseSession(transport: link).readForBackup() }
            #expect(link.base.frames(opcode: 7).isEmpty)
        }
        for command: UInt8 in [1, 3, 8, 14] {
            let link = try ZeroReplyReceiver()
            link.mutate = { op, frame in
                guard op == command else { return }
                switch op {
                case 1: frame[11] = 3 // a wired identity on a receiver
                case 3: frame[5] = 2
                case 8: frame[3] ^= 1
                default: frame[4] = 0
                }
            }
            #expect(throws: (any Error).self) { try VGNMouseSession(transport: link).readForBackup() }
            #expect(link.base.frames(opcode: 7).isEmpty)
        }
    }

    @Test func profileSwitchAndInvalidBatteryAreHandledSeparately() throws {
        let link = try ZeroReplyReceiver()
        var profiles = 0
        link.mutate = { op, frame in
            if op == 4 { frame[5] = 255 }
            if op == 14 { profiles += 1; frame[5] = UInt8(profiles) }
        }
        let session = VGNMouseSession(transport: link)
        #expect(try session.readDevice().batteryPercent == nil)
        #expect(throws: VGNDeviceError.self) { try session.readForBackup() }
        #expect(link.base.frames(opcode: 7).isEmpty)
    }
}

extension ReceiverReadTests {
    @Test func failedBackupPreventsEditEvenAfterTwoGoodReads() throws {
        let link = try ZeroReplyReceiver()
        let session = VGNMouseSession(transport: link)
        let expected = try session.readDevice()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data().write(to: root, options: .withoutOverwriting)
        defer { try? FileManager.default.removeItem(at: root) }
        for inconsistent in [false, true] {
            if inconsistent {
                var reads = 0
                link.mutate = { command, frame in
                    if command == 14 { reads += 1; frame[5] = UInt8(reads - 1) }
                }
            }
            #expect(throws: (any Error).self) {
                try session.withSafetyBackup(expected: expected, directory: root) { _, _ in
                    try session.setCurrentDPIIndex(1)
                }
            }
            #expect(link.base.frames(opcode: 7).isEmpty)
        }
        #expect(link.base.frames(opcode: 8).count == 26 * 5)
    }
}


extension ReceiverReadTests {
    @Test func receiverTailMustMatchPageOrRequestExactly() throws {
        for length: UInt8 in [0, 5, 6, 7, 8, 9, 10, 11] {
            let link = try ZeroReplyReceiver()
            link.mutate = { op, reply in
                if op == 8 && reply[3] == 250 { reply[4] = length }
            }
            let session = VGNMouseSession(transport: link)
            let page = session.readFlash(stopOnError: true)
            #expect(page.failedAddresses == ([6, 10].contains(length) ? [] : [250]))
            #expect(link.base.frames(opcode: 7).isEmpty)
        }
    }
}
