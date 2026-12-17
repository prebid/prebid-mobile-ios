/*   Copyright 2018-2025 Prebid.org, Inc.

 Licensed under the Apache License, Version 2.0 (the "License");
 you may not use this file except in compliance with the License.
 You may obtain a copy of the License at

 http://www.apache.org/licenses/LICENSE-2.0

 Unless required by applicable law or agreed to in writing, software
 distributed under the License is distributed on an "AS IS" BASIS,
 WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 See the License for the specific language governing permissions and
 limitations under the License.
 */

import XCTest
import WebKit
import OMSDK_Prebidorg

@testable import PrebidMobile

class OpenMeasurementSessionTests: XCTestCase {

    private var logToFile: LogToFileLock?

    override func setUp() {
        super.setUp()
        logToFile = .init()
    }

    override func tearDown() {
        logToFile = nil
        super.tearDown()
    }

    private func makeRealSession(webView: WKWebView) throws -> OpenMeasurementSession {
        let wrapper = OpenMeasurementWrapper()
        return try XCTUnwrap(wrapper.initializeWebViewSession(webView, contentUrl: nil) as? OpenMeasurementSession)
    }

    /// OMID returns NO with no error object for an obstruction that was already added: that is not an error and the
    /// ObjC original logged nothing for it (MRAIDController re-adds the same views on resize/expand).
    func testAddingSameFriendlyObstructionTwiceDoesNotLog() throws {
        let webView = WKWebView()
        let session = try makeRealSession(webView: webView)
        let obstruction = UIView()

        session.addFriendlyObstruction(obstruction, purpose: .modalViewControllerClose)
        XCTAssertFalse((Log.getLogFileAsString() ?? "").contains("‼️"), "First add must not log an error")

        session.addFriendlyObstruction(obstruction, purpose: .modalViewControllerClose)
        XCTAssertFalse((Log.getLogFileAsString() ?? "").contains("‼️"), "Duplicate add must not log an error")
        withExtendedLifetime(webView) {}
    }

    /// A genuine OMID error (a detailed reason longer than 50 characters) is still logged.
    func testFriendlyObstructionWithTooLongDetailedReasonLogs() throws {
        let webView = WKWebView()
        let session = try makeRealSession(webView: webView)

        session.addFriendlyObstruction(UIView(),
                                       obstructionType: .other,
                                       detailedReason: String(repeating: "a", count: 51))

        XCTAssertTrue((Log.getLogFileAsString() ?? "").contains("‼️"))
        withExtendedLifetime(webView) {}
    }

    /// `finish()` cancels the session's JS timers in a block on OM SDK's own queue, and OM SDK crashes in that block
    /// when the session is already gone. `stop()` keeps the finished session for a second, then lets it go.
    func testStopKeepsTheFinishedOMIDSessionForASecond() throws {
        let webView = WKWebView()
        weak var omidSession: OMIDPrebidorgAdSession?

        try autoreleasepool {
            let session = try makeRealSession(webView: webView)
            omidSession = session.session
            session.start()
            session.stop()
            XCTAssertNil(session.session)
        }

        XCTAssertNotNil(omidSession, "The finished OMID session must outlive stop()")

        let retained = expectation(description: "The finished OMID session stays alive for at least 500 ms")
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(500)) { [weak omidSession] in
            XCTAssertNotNil(omidSession, "The finished OMID session was released before 500 ms")
            retained.fulfill()
        }

        let released = expectation(description: "The finished OMID session is released")
        func check() {
            if omidSession == nil {
                released.fulfill()
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: check)
            }
        }
        check()
        wait(for: [retained, released], timeout: 5)
        withExtendedLifetime(webView) {}
    }
}
