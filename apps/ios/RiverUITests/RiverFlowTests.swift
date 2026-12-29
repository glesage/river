import XCTest

/// Uses River inside the app as a person would, on the public Freenet network.
/// Every step leaves a screenshot in the test report.
final class RiverFlowTests: XCTestCase {
    private let app = XCUIApplication()
    private var web: XCUIElement { app.webViews.firstMatch }

    override func setUp() {
        continueAfterFailure = false
        app.launch()
        XCTAssertTrue(web.buttons[containing: "Open room list"].waitForExistence(timeout: 60), "River did not open")
    }

    func testRoomAndMessages() {
        let room = "iOS test \(Int(Date().timeIntervalSince1970) % 100_000)"
        openRoomList()
        tap(web.buttons["Create Room"])
        type(room, into: web.textFields["Room Name"])
        type("Alice", into: web.textFields["Your Nickname"])
        tap(web.switches["Private room (messages will be encrypted)"])
        snapshot("1 new room")
        tap(web.buttons["Create Room"])
        tap(web.buttons["\(room) Private room"])

        send("Hello from an iPhone")
        send("Edit me")
        send("Delete me")
        snapshot("2 messages")

        tap(message("Hello from an iPhone"))
        snapshot("3 message options")
        tap(web.buttons["React with 👍"])
        XCTAssertTrue(web.switches["👍 1"].waitForExistence(timeout: 20), "The reaction is missing")

        tap(message("Hello from an iPhone"))
        tap(web.buttons["Reply"])
        send("A reply")

        tap(message("Edit me"))
        tap(web.buttons["Edit"])
        app.typeText(" - edited")
        tap(web.buttons["Save (Enter)"])
        XCTAssertTrue(message("Edit me - edited").waitForExistence(timeout: 20), "The edit is missing")

        tap(message("Delete me"))
        tap(web.buttons["Delete"])
        tap(web.buttons["Delete"])
        XCTAssertTrue(message("Delete me").waitForNonExistence(timeout: 20), "The message is still there")
        snapshot("4 reaction, reply, edit and delete")

        app.terminate()
        app.launch()
        XCTAssertTrue(message("A reply").waitForExistence(timeout: 60), "The room is not back after a relaunch")
        // Send first: River's handling of a fetched private room drops the edits,
        // reactions and deletions from view until the next message.
        send("Sent after a relaunch")
        XCTAssertTrue(web.switches["👍 1"].waitForExistence(timeout: 10), "The reaction is lost")
        XCTAssertTrue(message("Edit me - edited").exists)
        XCTAssertFalse(message("Delete me").exists)
        snapshot("5 after a relaunch")
    }

    /// The node stops in the background. The open room must work again on return.
    func testReturnFromBackground() {
        XCTAssertTrue(message("Type your message...").waitForExistence(timeout: 15), "No room is open")
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 15)
        app.activate()
        snapshot("10 on return")
        send("Back at \(Int(Date().timeIntervalSince1970))")
        snapshot("11 sent after return")
    }

    /// Leaves an invitation to the open room on the clipboard.
    func testCopyInvitation() {
        tap(web.buttons[containing: "Members, "])
        tap(web.buttons["Invite someone"])
        tap(web.buttons["Copy Code"])
        snapshot("6 invitation")
    }

    /// Joins the room of the invitation in RIVER_INVITATION, as a second person.
    func testJoinByInvitation() throws {
        let code = ProcessInfo.processInfo.environment["RIVER_INVITATION"] ?? ""
        try XCTSkipIf(code.isEmpty, "Needs an invitation from another device")
        openRoomList()
        tap(web.buttons["Enter invite code"])
        snapshot("7 join")
        type(code, into: web.textViews["Invite code"])
        tap(web.buttons["Join"])
        // The field holds a suggested name. Three taps select it.
        let name = web.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 30), "The invitation did not open")
        name.tap(withNumberOfTaps: 3, numberOfTouches: 1)
        name.typeText("Bob")
        snapshot("8 accept")
        tap(web.buttons["Accept"])
        XCTAssertTrue(message("Hello from an iPhone").waitForExistence(timeout: 60), "Alice's message is missing")
        send("Hello from Bob")
        snapshot("9 joined")
    }

    // MARK: Steps

    private func message(_ text: String) -> XCUIElement {
        web.staticTexts[text].firstMatch
    }

    private func openRoomList() {
        tap(web.buttons[containing: "Open room list"])
    }

    private func send(_ text: String) {
        let placeholder = message("Type your message...")
        XCTAssertTrue(placeholder.waitForExistence(timeout: 15), "The message field is missing")
        // The field lies over its placeholder, so tap the place, not the element.
        placeholder.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        app.typeText(text)
        tap(web.buttons["Send"])
        XCTAssertTrue(message(text).waitForExistence(timeout: 20), "\(text) did not appear")
    }

    private func type(_ text: String, into field: XCUIElement) {
        tap(field)
        field.firstMatch.typeText(text)
    }

    private func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.firstMatch.waitForExistence(timeout: 15), "\(element) is missing")
        element.firstMatch.tap()
    }

    private func snapshot(_ name: String) {
        // Let the last animation end.
        Thread.sleep(forTimeInterval: 1)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

private extension XCUIElementQuery {
    subscript(containing text: String) -> XCUIElement {
        matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
}
