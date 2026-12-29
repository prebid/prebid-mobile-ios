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

import AdSupport
import CoreLocation
import XCTest

@_spi(PBMInternal) @testable import PrebidMobile

// MARK: - The identifiers and the location an MRAID ad gets

final class MRAIDUserDataTests: XCTestCase {

    // A web view that records the commands for mraid.js instead of running them.
    private final class RecordingWebView: WebView {
        private(set) var commands = [String]()

        override func evaluateJavaScript(_ jsCommand: String) {
            commands.append(jsCommand)
        }
    }

    private let advertisingID = UUID(uuidString: "38400000-8CF0-11BD-B23E-10B96E40000D")!

    override func setUp() {
        super.setUp()
        UtilitiesForTesting.resetTargeting(.shared)
    }

    override func tearDown() {
        UtilitiesForTesting.resetTargeting(.shared)
        super.tearDown()
    }

    // MARK: Advertising ID

    func testAdvertisingIDIsGivenWithDeviceAccessConsent() throws {
        try stubAdvertisingID()
        Targeting.shared.subjectToGDPR = true
        Targeting.shared.purposeConsents = "1"

        XCTAssertTrue(makeWebView().buildMraidEnvObject().contains("ifa: '\(advertisingID.uuidString)'"))
    }

    func testAdvertisingIDIsNotGivenWithoutDeviceAccessConsent() throws {
        try stubAdvertisingID()
        Targeting.shared.subjectToGDPR = true
        Targeting.shared.purposeConsents = "0"

        // What a bid request does with the same consent.
        let bidRequest = ORTBBidRequest()
        DeviceInfoParameterBuilder(deviceAccessManager: DeviceAccessManager(rootViewController: nil)).build(bidRequest)
        XCTAssertNil(bidRequest.device.ifa)

        let env = makeWebView().buildMraidEnvObject()

        XCTAssertFalse(env.contains(advertisingID.uuidString), env)
        XCTAssertTrue(env.contains("ifa: ''"), env)
    }

    // MARK: App ID

    func testAppIDIsTheBundleIdentifier() {
        let env = makeWebView().buildMraidEnvObject(bundle: MockBundle())

        XCTAssertTrue(env.contains("appId: 'Mock.Bundle.Identifier'"), env)
    }

    func testAppIDIsEmptyWithoutBundleIdentifier() {
        let bundle = MockBundle()
        bundle.mockBundleIdentifier = nil

        let env = makeWebView().buildMraidEnvObject(bundle: bundle)

        XCTAssertTrue(env.contains("appId: ''"), env)
    }

    // MARK: Location

    func testLocationIsGivenWhenAppSharesLocation() {
        XCTAssertEqual(locationCommands(shareGeoLocation: true).count, 1)
    }

    func testLocationIsNotGivenWhenAppDoesNotShareLocation() {
        XCTAssertEqual(locationCommands(shareGeoLocation: false), [])
    }

    // MARK: Helpers

    private func makeWebView() -> RecordingWebView {
        RecordingWebView(frame: CGRect(x: 0, y: 0, width: 320, height: 50), creativeModel: nil, targeting: .shared)
    }

    private func locationCommands(shareGeoLocation: Bool) -> [String] {
        let initialShareGeoLocation = Prebid.shared.shareGeoLocation
        let initialLocation = LocationManager.shared.location
        defer {
            Prebid.shared.shareGeoLocation = initialShareGeoLocation
            LocationManager.shared.location = initialLocation
        }

        Prebid.shared.shareGeoLocation = shareGeoLocation
        LocationManager.shared.location = CLLocation(coordinate: CLLocationCoordinate2D(latitude: 34.149335, longitude: -118.1328249),
                                                     altitude: 0,
                                                     horizontalAccuracy: 5,
                                                     verticalAccuracy: 5,
                                                     timestamp: Date())
        XCTAssertTrue(LocationManager.shared.coordinatesAreValid)

        let webView = makeWebView()
        webView.prepareForMRAID(withRootViewController: nil)

        return webView.commands.filter { $0.hasPrefix("mraid.setLocation") }
    }

    // Without the tracking permission the system returns zeros, so a real ID has to be put in its place.
    private func stubAdvertisingID() throws {
        let method = try XCTUnwrap(class_getInstanceMethod(ASIdentifierManager.self,
                                                           #selector(getter: ASIdentifierManager.advertisingIdentifier)))
        let advertisingID = advertisingID as NSUUID
        let block: @convention(block) (AnyObject) -> NSUUID = { _ in advertisingID }
        let original = method_setImplementation(method, imp_implementationWithBlock(block))
        addTeardownBlock {
            method_setImplementation(method, original)
        }
    }
}
