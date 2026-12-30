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

    private func makeRealNativeSession() throws -> OpenMeasurementSession {
        let libraryManager = MockPrebidJSLibraryManager()
        libraryManager.omsdkScript = "{}"
        let wrapper = OpenMeasurementWrapper()
        wrapper.libraryManager = libraryManager

        let resource = VideoVerificationResource()
        resource.url = "https://example.com/omid.js"
        let verificationParameters = VideoVerificationParameters()
        verificationParameters.verificationResources.append(resource)

        let session = wrapper.initializeNativeVideoSession(UIView(), verificationParameters: verificationParameters)
        return try XCTUnwrap(session as? OpenMeasurementSession)
    }

    /// `finish()` leaves work on OM SDK's own queue, and `stop()` releases the session before that work runs. OM SDK
    /// 1.6.14 crashed there. It is a race, so repeat it.
    func testStopReleasesTheFinishedNativeSessionWithoutACrash() throws {
        for _ in 0..<50 {
            weak var omidSession: OMIDPrebidorgAdSession?

            try autoreleasepool {
                let session = try makeRealNativeSession()
                omidSession = session.session
                XCTAssertNotNil(omidSession)
                session.start()
                session.stop()
            }

            XCTAssertNil(omidSession, "stop() must release the finished OMID session")
        }

        // Give the queued work of the last sessions time to run.
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5))
    }
}
