import XCTest
@testable import LockMiniCore

final class LockMiniCoreTests: XCTestCase {
    func testPairRoundTrip() {
        let data = Wire.encodeCommand(.pair(code: "123456"))
        XCTAssertEqual(data, Data([0x01, 0x31, 0x32, 0x33, 0x34, 0x35, 0x36]))
        XCTAssertEqual(Wire.decodeCommand(data!), .pair(code: "123456"))
        XCTAssertNil(Wire.encodeCommand(.pair(code: "12345")))
        XCTAssertNil(Wire.encodeCommand(.pair(code: "12345A")))
    }

    func testLockRoundTrip() {
        let token = Data(repeating: 0xAB, count: 32)
        let nonce = Data(repeating: 0x11, count: 8)
        let data = Wire.encodeCommand(.lock(token: token, nonce: nonce, rssi: -62))
        XCTAssertEqual(data?.count, 42)
        XCTAssertEqual(Wire.decodeCommand(data!), .lock(token: token, nonce: nonce, rssi: -62))
    }

    func testInfoRoundTripAndChineseName() {
        let info = InfoPayload(
            paired: true,
            accessibilityGranted: false,
            machineAllowed: true,
            preset: .room,
            nonce: Data(repeating: 0x22, count: 8),
            name: "Mac mini"
        )
        let decoded = Wire.decodeInfo(Wire.encodeInfo(info)!)
        XCTAssertEqual(decoded, info)
    }

    func testResponses() {
        let token = Data(repeating: 0x07, count: 32)
        XCTAssertEqual(
            Wire.decodeResponse(Wire.encodeResponse(.pairOK(token: token, preset: .near))),
            .pairOK(token: token, preset: .near)
        )
        XCTAssertEqual(Wire.decodeResponse(Data([0x82])), .locked)
        XCTAssertEqual(Wire.decodeResponse(Data([0x83])), .alreadyLocked)
        XCTAssertEqual(Wire.decodeResponse(Data([0x8F, 5])), .error(.needsAccessibility))
        XCTAssertNil(Wire.decodeResponse(Data([0x8F, 99])))
    }

    func testTokenCompare() {
        XCTAssertTrue(Wire.tokensMatch(Data([1, 2, 3]), Data([1, 2, 3])))
        XCTAssertFalse(Wire.tokensMatch(Data([1, 2, 3]), Data([1, 2, 4])))
        XCTAssertFalse(Wire.tokensMatch(Data([1]), Data([1, 2])))
    }

    func testNonceExpiresAndRotates() {
        let start = Date(timeIntervalSince1970: 1_000)
        var window = NonceWindow(value: Data(repeating: 9, count: 8), issuedAt: start)
        XCTAssertTrue(window.accepts(Data(repeating: 9, count: 8), now: start.addingTimeInterval(30)))
        XCTAssertFalse(window.accepts(Data(repeating: 9, count: 8), now: start.addingTimeInterval(31)))
        XCTAssertFalse(window.accepts(Data(repeating: 1, count: 8), now: start))
        window = window.rotated(to: Data(repeating: 4, count: 8), now: start.addingTimeInterval(5))
        XCTAssertFalse(window.accepts(Data(repeating: 9, count: 8), now: start.addingTimeInterval(5)))
        XCTAssertTrue(window.accepts(Data(repeating: 4, count: 8), now: start.addingTimeInterval(5)))
    }

    func testControlCanRequestDisplayWakeWithoutChangingLegacyLockPackets() {
        let token = Data(repeating: 1, count: LockMiniIDs.tokenLength)
        let nonce = Data(repeating: 2, count: LockMiniIDs.nonceLength)
        let lock = Command.lock(token: token, nonce: nonce, rssi: -50)
        let lockOrWake = Command.lock(token: token, nonce: nonce, rssi: -50, wakeIfLocked: true)
        XCTAssertEqual(Wire.encodeCommand(lock)?.first, 0x02)
        XCTAssertEqual(Wire.encodeCommand(lockOrWake)?.first, 0x03)
        XCTAssertEqual(Wire.encodeCommand(lockOrWake).flatMap(Wire.decodeCommand), lockOrWake)
        XCTAssertEqual(Wire.decodeResponse(Wire.encodeResponse(.displayWakeRequested)), .displayWakeRequested)

        var info = InfoPayload(
            paired: true, accessibilityGranted: true, machineAllowed: true,
            preset: .room, nonce: nonce, name: "Mac mini"
        )
        XCTAssertEqual(Wire.encodeInfo(info).flatMap(Wire.decodeInfo)?.supportsDisplayWake, false)
        info.supportsDisplayWake = true
        XCTAssertEqual(Wire.encodeInfo(info).flatMap(Wire.decodeInfo), info)
    }

    func testPhoneScreenRequestsAndStatusRoundTrip() {
        let token = Data(repeating: 1, count: LockMiniIDs.tokenLength)
        let nonce = Data(repeating: 2, count: LockMiniIDs.nonceLength)
        for perform in [false, true] {
            let command = Command.screen(token: token, nonce: nonce, rssi: -55, perform: perform)
            XCTAssertEqual(Wire.encodeCommand(command).flatMap(Wire.decodeCommand), command)
        }
        for asleep in [false, true] {
            let response = Response.displayStatus(asleep: asleep)
            XCTAssertEqual(Wire.decodeResponse(Wire.encodeResponse(response)), response)
        }
        XCTAssertNil(Wire.decodeResponse(Data([0x85, 2])))

        var info = InfoPayload(
            paired: true, accessibilityGranted: true, machineAllowed: true,
            preset: .room, nonce: nonce, name: "Mac mini"
        )
        XCTAssertEqual(Wire.encodeInfo(info).flatMap(Wire.decodeInfo)?.supportsScreenControl, false)
        info.supportsScreenControl = true
        XCTAssertEqual(Wire.encodeInfo(info).flatMap(Wire.decodeInfo), info)
    }

    func testProximity() {
        XCTAssertEqual(decideProximity(rssi: -70, minimumRSSI: ProximityPreset.room.minimumRSSI), .nearby)
        XCTAssertEqual(decideProximity(rssi: -71, minimumRSSI: ProximityPreset.room.minimumRSSI), .tooFar)
        XCTAssertEqual(decideProximity(rssi: -58, minimumRSSI: ProximityPreset.near.minimumRSSI), .nearby)
        XCTAssertEqual(decideProximity(rssi: -82, minimumRSSI: ProximityPreset.farther.minimumRSSI), .nearby)
        XCTAssertEqual(decideProximity(rssi: 127, minimumRSSI: -70), .unknown)
        XCTAssertEqual(decideProximity(rssi: 0, minimumRSSI: -70), .nearby)
        XCTAssertEqual(decideProximity(rssi: -85, minimumRSSI: ProximityPreset.pairingMinimumRSSI), .nearby)
        XCTAssertEqual(decideProximity(rssi: -86, minimumRSSI: ProximityPreset.pairingMinimumRSSI), .tooFar)
    }

    func testMacFamily() {
        XCTAssertEqual(decideMacFamily(modelIdentifier: "Mac14,3", marketingName: nil), .allow)
        XCTAssertEqual(decideMacFamily(modelIdentifier: "Mac14,12", marketingName: nil), .allow)
        XCTAssertEqual(decideMacFamily(modelIdentifier: "Mac16,10", marketingName: "Mac mini"), .allow)
        XCTAssertEqual(decideMacFamily(modelIdentifier: "Macmini9,1", marketingName: nil), .allow)
        XCTAssertEqual(decideMacFamily(modelIdentifier: "Mac99,1", marketingName: "Mac mini (future)"), .allow)

        XCTAssertEqual(decideMacFamily(modelIdentifier: "Mac14,2", marketingName: nil), .refuseNotebook)
        XCTAssertEqual(decideMacFamily(modelIdentifier: "MacBookAir10,1", marketingName: nil), .refuseNotebook)
        XCTAssertEqual(decideMacFamily(modelIdentifier: "Mac14,3", marketingName: "MacBook Air"), .refuseNotebook)
        XCTAssertEqual(decideMacFamily(modelIdentifier: "Mac99,9", marketingName: "MacBook Air"), .refuseNotebook)

        XCTAssertEqual(decideMacFamily(modelIdentifier: "iMac21,1", marketingName: nil), .refuseOther)
        XCTAssertEqual(decideMacFamily(modelIdentifier: "Mac15,4", marketingName: nil), .refuseOther)
        XCTAssertEqual(decideMacFamily(modelIdentifier: "Mac14,13", marketingName: "Mac Studio"), .refuseOther)

        XCTAssertEqual(decideMacFamily(modelIdentifier: "Mac99,1", marketingName: nil), .unknown)
        XCTAssertEqual(decideMacFamily(modelIdentifier: "Mac16,11", marketingName: nil), .allow)
    }
}
