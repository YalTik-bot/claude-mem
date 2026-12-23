import SamsungTVKit
import XCTest

/// Runs inside the app, because the Keychain needs a signed host.
final class KeychainTests: XCTestCase {
    private let keychain = KeychainManager(service: "app.remoteone.tests")

    override func tearDown() { try? keychain.removeAll() }

    func testStoresReplacesAndRemoves() throws {
        XCTAssertNil(try keychain.credential(for: "tv"))
        try keychain.save(PairingCredential(token: "1", certificateFingerprint: "aa"), for: "tv")
        try keychain.save(PairingCredential(token: "2", certificateFingerprint: "aa"), for: "tv")
        try keychain.save(PairingCredential(), for: "other")
        XCTAssertEqual(try keychain.credential(for: "tv"), PairingCredential(token: "2", certificateFingerprint: "aa"))
        try keychain.remove(for: "tv")
        XCTAssertNil(try keychain.credential(for: "tv"))
        XCTAssertNotNil(try keychain.credential(for: "other"))
        try keychain.removeAll()
        XCTAssertNil(try keychain.credential(for: "other"))
        XCTAssertNoThrow(try keychain.removeAll(), "clearing twice is fine")
    }

    func testAppDeclaresWhatItNeeds() {
        let info = Bundle.main.infoDictionary ?? [:]
        let security = info["NSAppTransportSecurity"] as? [String: Any]
        XCTAssertEqual(security?["NSAllowsLocalNetworking"] as? Bool, true)
        XCTAssertNil(security?["NSAllowsArbitraryLoads"], "App Transport Security stays on")
        XCTAssertEqual(info["NSBonjourServices"] as? [String], [BonjourSource.serviceType])
        XCTAssertNotNil(info["NSLocalNetworkUsageDescription"])
    }
}
