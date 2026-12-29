//
// Copyright 2018-2025 Prebid.org, Inc.

// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at

// http://www.apache.org/licenses/LICENSE-2.0

// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
//

import XCTest

@testable import PrebidMobile

final class MRAIDOpenTapTests: PBMHTMLCreativeTest_Base {

    private let openCommand = UtilitiesForTesting.getMRAIDURL("open/http%3A%2F%2Fexample.com")

    func testOpenWithoutTapIsBlockedAndNotCountedAsClick() {
        expectClick(false)
        var errors = [MRAIDAction]()
        mockWebView.mock_MRAID_error = { _, action in errors.append(action) }

        htmlCreative.webView(mockWebView, receivedMRAIDLink: openCommand)

        waitForExpectations(timeout: 1)
        XCTAssertFalse(htmlCreative.clickthroughVisible)
        XCTAssertEqual(errors, [.open])
    }

    func testOpenWithoutTapDoesNotLogTheURL() {
        let logger = RecordingLogger()
        Log.setCustomLogger(logger)
        defer { Log.setCustomLogger(SDKConsoleLogger()) }

        let url = "https://name:password@example.com:8443/secret-path?key=secret-query#secret-fragment"
        let encodedURL = url.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
        htmlCreative.webView(mockWebView, receivedMRAIDLink: UtilitiesForTesting.getMRAIDURL("open/\(encodedURL)"))

        XCTAssertEqual(logger.warnings.count, 1, "\(logger.warnings)")
        for message in logger.messages {
            for part in ["password", "example.com", "8443", "secret"] {
                XCTAssertFalse(message.contains(part), message)
            }
        }
    }

    func testOpenAfterTapOpensAndCountsClick() {
        expectClick(true)

        mockWebView.recordTapEvent(mockWebView.tapGestureRecognizer)
        htmlCreative.webView(mockWebView, receivedMRAIDLink: openCommand)

        waitForExpectations(timeout: 1)
        XCTAssertTrue(htmlCreative.clickthroughVisible)
    }

    // `expand(url)` shows the second part of the ad in its own web view, with its own taps.
    func testOpenBySecondPartOfExpandedAdNeedsTapOnThatPart() {
        let secondPart = MockPBMWebView()
        secondPart.isViewable = true

        var clicks = 0
        creativeWasClickedHandler = { _ in clicks += 1 }

        mockWebView.recordTapEvent(mockWebView.tapGestureRecognizer)
        htmlCreative.webView(secondPart, receivedMRAIDLink: openCommand)
        XCTAssertEqual(clicks, 0)

        secondPart.recordTapEvent(secondPart.tapGestureRecognizer)
        htmlCreative.webView(secondPart, receivedMRAIDLink: openCommand)
        XCTAssertEqual(clicks, 1)
    }

    private final class RecordingLogger: PrebidLogger {
        private(set) var messages = [String]()
        private(set) var warnings = [String]()

        func error(_ object: Any, filename: String, line: Int, function: String) { messages.append("\(object)") }
        func info(_ object: Any, filename: String, line: Int, function: String) { messages.append("\(object)") }
        func debug(_ object: Any, filename: String, line: Int, function: String) { messages.append("\(object)") }
        func verbose(_ object: Any, filename: String, line: Int, function: String) { messages.append("\(object)") }
        func severe(_ object: Any, filename: String, line: Int, function: String) { messages.append("\(object)") }
        func whereAmI(filename: String, line: Int, function: String) {}

        func warn(_ object: Any, filename: String, line: Int, function: String) {
            messages.append("\(object)")
            warnings.append("\(object)")
        }
    }

    private func expectClick(_ isExpected: Bool) {
        let click = expectation(description: "The click is reported")
        click.isInverted = !isExpected
        creativeWasClickedHandler = { _ in click.fulfill() }

        let tracking = expectation(description: "The click is tracked")
        tracking.isInverted = !isExpected
        mockEventTracker.mock_trackEvent = { event in
            if event == .click { tracking.fulfill() }
        }
    }
}
