import XCTest

/// Drives the real app against `Tools/mock_tv.py`, over real sockets.
/// This proves the app and the protocol as documented, not a physical TV.
///
/// Start the mock first and pass its address as TEST_RUNNER_MOCK_TV_HOST.
final class RemoteFlowTests: XCTestCase {
    private var host = ""
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
        host = ProcessInfo.processInfo.environment["MOCK_TV_HOST"] ?? ""
        try XCTSkipIf(host.isEmpty, "MOCK_TV_HOST isn't set")
        app.launchArguments = ["--reset"]
    }

    func testUnencryptedTV() throws {
        try mock("reset?secure=0")
        connect()

        let consent = app.buttons["Connect anyway"]
        XCTAssertTrue(consent.waitForExistence(timeout: 15), "the plain port needs the user's agreement")
        capture("03-consent")
        consent.tap()

        XCTAssertTrue(app.staticTexts["Please allow Remote One on your Samsung television."].waitForExistence(timeout: 10))
        capture("04-authorization")
        waitUntilConnected()
        capture("05-remote")

        for key in ["KEY_UP", "KEY_DOWN", "KEY_LEFT", "KEY_RIGHT", "KEY_ENTER", "KEY_RETURN", "KEY_HOME", "KEY_MENU",
                    "KEY_VOLUP", "KEY_VOLDOWN", "KEY_MUTE", "KEY_CHUP", "KEY_CHDOWN",
                    "KEY_REWIND", "KEY_PLAY", "KEY_PAUSE", "KEY_STOP", "KEY_FF"] {
            press(key)
            try expect("Click \(key)")
        }
        element("KEY_VOLUP").press(forDuration: 1.2)
        try expect("Press KEY_VOLUP")
        try expect("Release KEY_VOLUP")

        open("Keypad")
        for digit in 0...9 { press("KEY_\(digit)"); try expect("Click KEY_\(digit)") }
        capture("06-keypad")
        goBack()

        open("Touchpad")
        let pad = element("touchpad")
        XCTAssertTrue(pad.waitForExistence(timeout: 5))
        capture("07-touchpad")
        try mock("clear")
        pad.swipeLeft()
        try expect("Click KEY_LEFT")
        pad.tap()
        try expect("Click KEY_ENTER")
        goBack()

        open("Keyboard")
        try mock("ime")
        XCTAssertTrue(app.staticTexts["The TV is ready for text."].waitForExistence(timeout: 5))
        let field = app.textFields["tv-text"]
        field.tap()
        field.typeText("strand")
        try expect("Text strand")
        capture("08-keyboard")
        field.typeText("\n")
        try expect("EndText")
        goBack()

        open("Apps")
        XCTAssertTrue(app.buttons["YouTube"].waitForExistence(timeout: 10))
        capture("09-apps")
        app.buttons["YouTube"].tap()
        try expect("Launch 111299001912 DEEP_LINK")
        goBack()

        open("Source")
        press("KEY_SOURCE")
        try expect("Click KEY_SOURCE")
        capture("10-source")
        goBack()

        for (index, screen) in ["Connection diagnostics", "Troubleshooting", "Privacy", "About Remote One"].enumerated() {
            app.buttons["Settings"].tap()
            if index == 0 { capture("11-settings") }
            let row = app.buttons[screen]
            if !row.isHittable { app.swipeUp() }
            row.tap()
            sleep(index == 0 ? 6 : 1)
            capture("\(12 + index)-\(screen.lowercased().replacingOccurrences(of: " ", with: "-"))")
            goBack()
            goBack()
        }

        // Last, because the mock goes silent like a TV that turns off.
        element("power").tap()
        try expect("Click KEY_POWER")
        XCTAssertTrue(app.staticTexts["Your TV no longer responds, so it's off."].waitForExistence(timeout: 40)
            || element("notice").exists)
        capture("16-off")
    }

    func testEncryptedTVPairsAndReusesItsToken() throws {
        try mock("reset?secure=1")
        connect()
        waitUntilConnected()
        XCTAssertFalse(app.buttons["Connect anyway"].exists)
        press("KEY_HOME")
        try expect("Click KEY_HOME")
        try expect("Paired secure token=none")

        // A second start has to reconnect by itself, with the token.
        app.terminate()
        app.launchArguments = []
        app.launch()
        waitUntilConnected()
        try expect("Paired secure token=24681357")
    }

    func testLosingTheConnectionRecovers() throws {
        try mock("reset?secure=1")
        connect()
        waitUntilConnected()
        try mock("drop")
        try expect("Paired secure token=24681357")
        waitUntilConnected()
        press("KEY_UP")
        try expect("Click KEY_UP")
    }

    func testWrongAddressIsExplained() throws {
        try mock("reset?secure=0")
        app.launch()
        app.buttons["Find my TV"].tap()
        app.buttons["Enter IP address"].tap()
        let field = app.textFields["ip-address"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("8.8.8.8\n")
        XCTAssertTrue(element("address-problem").waitForExistence(timeout: 5))
    }

    // MARK: Steps

    private func connect() {
        app.launch()
        XCTAssertTrue(app.buttons["Find my TV"].waitForExistence(timeout: 20))
        capture("01-welcome")
        app.buttons["Find my TV"].tap()
        let manual = app.buttons["Enter IP address"]
        XCTAssertTrue(manual.waitForExistence(timeout: 10))
        capture("02-discovery")
        manual.tap()
        let field = app.textFields["ip-address"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(host + "\n")
    }

    private func waitUntilConnected() {
        let status = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Connected' OR label CONTAINS ', Connected'")).firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 30), "never connected")
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func press(_ key: String) {
        let button = element(key)
        XCTAssertTrue(button.waitForExistence(timeout: 5), "\(key) isn't on screen")
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    private func open(_ name: String) {
        let button = app.buttons[name].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "\(name) isn't on screen")
        button.tap()
    }

    private func goBack() { app.navigationBars.buttons.element(boundBy: 0).tap() }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: Mock TV

    @discardableResult private func mock(_ command: String) throws -> String {
        try String(contentsOf: XCTUnwrap(URL(string: "http://\(host):8009/\(command)")), encoding: .utf8)
    }

    /// Waits until the mock received something, which is the only proof that counts.
    private func expect(_ line: String, file: StaticString = #filePath, at number: UInt = #line) throws {
        for _ in 0..<60 {
            if try mock("log").split(separator: "\n").contains(where: { $0 == line }) { return }
            usleep(250_000)
        }
        XCTFail("The TV never received '\(line)'. It got:\n\(try mock("log"))", file: file, line: number)
    }
}
