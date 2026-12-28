import XCTest

@testable import River

final class LinkPolicyTests: XCTestCase {
    private let origin = URL(string: "http://127.0.0.1:7509")!

    private func destination(_ link: String) -> LinkPolicy {
        LinkPolicy.destination(of: URL(string: link)!, nodeOrigin: origin)
    }

    func testNodePagesStayInTheApp() {
        XCTAssertEqual(destination("http://127.0.0.1:7509/v1/contract/web/abc/?invitation=x"), .app)
    }

    func testWebLinksOpenInTheBrowser() {
        XCTAssertEqual(destination("https://freenet.org/quickstart"), .browser)
        XCTAssertEqual(destination("http://example.com/"), .browser)
        XCTAssertEqual(destination("mailto:someone@example.com"), .browser)
    }

    func testOtherLoopbackPagesAreRefused() {
        XCTAssertEqual(destination("http://127.0.0.1:7510/"), .refused)
        XCTAssertEqual(destination("http://LOCALHOST:7509/"), .refused)
        XCTAssertEqual(destination("http://127.0.0.2/"), .refused)
        XCTAssertEqual(destination("http://[::1]:7509/"), .refused)
        XCTAssertEqual(destination("http://0.0.0.0:7509/"), .refused)
        XCTAssertEqual(destination("http://[::]:7509/"), .refused)
        XCTAssertEqual(destination("http://[::ffff:127.0.0.1]:7509/"), .refused)
        XCTAssertEqual(destination("http://localhost.:7509/"), .refused)
        XCTAssertEqual(destination("http://river.localhost:7509/"), .refused)
    }

    func testOtherSchemesAreRefused() {
        XCTAssertEqual(destination("file:///etc/passwd"), .refused)
        XCTAssertEqual(destination("javascript:alert(1)"), .refused)
        XCTAssertEqual(destination("otherapp://open"), .refused)
    }
}

final class NetworkPolicyTests: XCTestCase {
    private func restarts(from start: NetworkLink?, to now: NetworkLink, failed: Bool = false) -> Bool {
        NetworkPolicy.shouldRestart(startedOn: start, now: now, startFailed: failed)
    }

    func testAnotherLinkRestartsTheNode() {
        XCTAssertTrue(restarts(from: .wifi, to: .cellular))
        XCTAssertTrue(restarts(from: .cellular, to: .wifi))
        XCTAssertTrue(restarts(from: .offline, to: .wifi))
    }

    func testTheSameLinkLeavesTheNodeAlone() {
        XCTAssertFalse(restarts(from: .wifi, to: .wifi))
        XCTAssertFalse(restarts(from: nil, to: .wifi))
    }

    func testLosingTheNetworkLeavesTheNodeAlone() {
        XCTAssertFalse(restarts(from: .wifi, to: .offline))
        XCTAssertFalse(restarts(from: .offline, to: .offline, failed: true))
    }

    func testAFailedStartIsRepeatedOnceOnline() {
        XCTAssertTrue(restarts(from: .wifi, to: .wifi, failed: true))
    }
}
