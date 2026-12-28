/*   Copyright 2018-2026 Prebid.org, Inc.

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

import OMSDK_Prebidorg
import XCTest

@testable import PrebidMobile

/// Runs the real OM SDK with a service script that records its commands.
class NativeAdOMSessionTests: XCTestCase {

    private let started = ["startSession", "publishLoadedEvent"]
    private let viewed = ["startSession", "publishLoadedEvent", "publishImpressionEvent"]
    private let finished = ["startSession", "publishLoadedEvent", "finishSession"]
    private let viewedAndFinished = ["startSession", "publishLoadedEvent", "publishImpressionEvent", "finishSession"]

    private var recorder: OMCommandRecorder!
    private var requestedURLs = [String]()
    private var adWindow: UIWindow?

    override func setUp() {
        super.setUp()

        recorder = OMCommandRecorder()
        requestedURLs = []
    }

    override func tearDown() {
        adWindow?.isHidden = true
        adWindow = nil
        recorder.stop()
        recorder = nil

        super.tearDown()
    }

    // MARK: - Verification scripts

    func testUsesOnlyJavaScriptTrackersWithTheOpenMeasurementEvent() throws {
        var trackers = [[String : Any]]()
        for event in [nil, 1, 2, 3, 4, 500, 555] as [Int?] {
            for method in [nil, 1, 2, 500] as [Int?] {
                var tracker: [String : Any] = ["url": "https://v.example/\(event ?? 0)/\(method ?? 0)"]
                tracker["event"] = event
                tracker["method"] = method
                trackers.append(tracker)
            }
        }

        let nativeAd = try makeNativeAd(eventTrackers: trackers)

        XCTAssertEqual(nativeAd.verificationParameters().verificationResources.map(\.url), ["https://v.example/555/2"])
    }

    // The Android SDK uses the same rule.
    func testEventAndMethodMustBeTheExactNumbers() throws {
        let nativeAd = try makeNativeAd()
        // Raw JSON, because `makeNativeAd(eventTrackers:)` writes 555.0 as 555.
        nativeAd.nativeAdMarkup = NativeAdMarkup(jsonString: """
        {"eventtrackers": [
            {"event": 555, "method": 2, "url": "integers"},
            {"event": 555.0, "method": 2.0, "url": "integers with a fraction of zero"},
            {"event": 555.5, "method": 2, "url": "another event"},
            {"event": 555, "method": 2.9, "url": "another method"},
            {"event": "555", "method": 2, "url": "event as a string"},
            {"event": 555, "method": "2", "url": "method as a string"}
        ]}
        """)

        XCTAssertEqual(
            nativeAd.verificationParameters().verificationResources.map(\.url),
            ["integers", "integers with a fraction of zero"]
        )
    }

    func testRunsEveryUsableScriptInOneSession() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [
            script(url: "https://v.example/a.js", vendorKey: "vendor-a", parameters: "params-a"),
            script(url: "", vendorKey: "vendor-empty", parameters: "params-empty"),
            script(url: nil, vendorKey: "vendor-nil", parameters: "params-nil"),
            script(url: "https://v.example/no-vendor.js", parameters: "params"),
            script(url: "https://v.example/no-parameters.js", vendorKey: "vendor"),
            script(url: "https://v.example/b.js", vendorKey: "vendor-b", parameters: "params-b")
        ])
        let view = UIView()

        XCTAssertTrue(nativeAd.registerView(view: view, clickableViews: nil))
        waitForEvents([started])

        // OM SDK takes the vendor key and the parameters only together.
        XCTAssertEqual(try scripts(ofSession: 0), [
            "https://v.example/a.js": ["vendor-a", "params-a"],
            "https://v.example/no-vendor.js": [],
            "https://v.example/no-parameters.js": [],
            "https://v.example/b.js": ["vendor-b", "params-b"]
        ])
    }

    func testBlankVendorKeyOrParametersCountAsMissing() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [
            script(url: "https://v.example/blank-vendor.js", vendorKey: " ", parameters: "params"),
            script(url: "https://v.example/blank-parameters.js", vendorKey: "vendor", parameters: "\n\t "),
            script(url: "https://v.example/both-blank.js", vendorKey: " ", parameters: " "),
            script(url: "https://v.example/spaces-around.js", vendorKey: " vendor ", parameters: " params ")
        ])
        let view = UIView()

        nativeAd.registerView(view: view, clickableViews: nil)
        waitForEvents([started])

        XCTAssertEqual(try scripts(ofSession: 0), [
            "https://v.example/blank-vendor.js": [],
            "https://v.example/blank-parameters.js": [],
            "https://v.example/both-blank.js": [],
            "https://v.example/spaces-around.js": [" vendor ", " params "]
        ])
    }

    func testRunsOnlyScriptsWithAnAbsoluteWebURL() throws {
        let usableURLs = [
            "HTTP://v.example:8080/b.js",
            "https://my_host.example/c.js",
            "https://v.example/a.js?x=%7Bq%7D#f"
        ]
        let unusableURLs = [
            // Not absolute
            "omid.js", "/omid.js", "//v.example/omid.js", "v.example/omid.js",
            // Another scheme
            "ftp://v.example/omid.js", "file:///omid.js", "data:text/javascript,1", "javascript:void(0)",
            // No host
            "https://", "https:///omid.js", "https:omid.js", "https://:8080/omid.js",
            // Characters that must be escaped, and a wrong escape
            " https://v.example/omid.js", "https://v.example/omid.js ", "https://v.example/a b.js",
            "https://v.example/omid.js?x=a|b", "https://v.example/omid.js?x={y}", "https://v.example/omid.js?x=100%&y=1"
        ]
        let nativeAd = try makeNativeAd(eventTrackers: (unusableURLs + usableURLs).map { script(url: $0) })
        let view = UIView()

        nativeAd.registerView(view: view, clickableViews: nil)
        waitForEvents([started])

        XCTAssertEqual(try scripts(ofSession: 0).keys.sorted(), usableURLs)
    }

    // The URL and the parameters of a script may hold tokens, and the price of the bid replaces its macro in both.
    func testLogOfABrokenScriptHasNoTokens() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [
            script(url: nil, vendorKey: "vendor-nil", parameters: "secret"),
            script(url: "secret.js?t=secret", vendorKey: "vendor-relative", parameters: "secret"),
            script(
                url: "https://secret:secret@invalid.example/${AUCTION_PRICE}/a b.js?p=${AUCTION_PRICE}#secret",
                vendorKey: "vendor-invalid",
                parameters: "secret"
            ),
            // Runs, but without the parameters
            script(url: "https://no-vendor.example/${AUCTION_PRICE}/omid.js?t=secret", parameters: "secret p=${AUCTION_PRICE}")
        ])
        let view = UIView()

        let log = withExtendedLifetime(LogToFileLock()) {
            nativeAd.registerView(view: view, clickableViews: nil)
            return Log.getLogFileAsString() ?? ""
        }

        XCTAssertFalse(log.contains("secret"), "Log: \(log)")
        // Not the bare price: the time of a log line may contain the same digits.
        for pricePart in ["/1.25", "p=1.25"] {
            XCTAssertFalse(log.contains(pricePart), "Log: \(log)")
        }
        for name in [
            "vendor-nil", "vendor-relative", "invalid.example, vendorKey: vendor-invalid", "no-vendor.example"
        ] {
            XCTAssertTrue(log.contains(name), "The log has to name \(name). Log: \(log)")
        }
    }

    func testReplacesAuctionPriceInTheURLAndTheParameters() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [
            script(url: "https://v.example/a.js?p=${AUCTION_PRICE}", vendorKey: "vendor", parameters: "p=${AUCTION_PRICE}")
        ])
        let view = UIView()

        nativeAd.registerView(view: view, clickableViews: nil)
        waitForEvents([started])

        XCTAssertEqual(try scripts(ofSession: 0), ["https://v.example/a.js?p=1.25": ["vendor", "p=1.25"]])
    }

    func testScriptIsNotRequestedAsAPixel() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [script(), pixel(url: "https://t.example/imp")])

        nativeAd.trackImpression()

        XCTAssertEqual(requestedURLs, ["https://t.example/imp"])
    }

    // MARK: - The ad works without a session

    func testAdWithoutUsableScriptsHasNoSession() throws {
        try assertWorksWithoutSession(makeNativeAd(eventTrackers: [
            script(url: ""),
            script(url: "omid.js"),
            ["event": 1, "method": 2, "url": "https://t.example/tracker.js"],
            pixel(url: "https://t.example/imp")
        ]))
    }

    func testAdHasNoSessionWhenOMSDKIsNotActivated() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [script(), pixel(url: "https://t.example/imp")])
        let wrapper = OpenMeasurementWrapper(sdk: SDKWithFailingActivation())
        wrapper.libraryManager = recorder.wrapper.libraryManager
        nativeAd.measurementWrapper = wrapper

        try assertWorksWithoutSession(nativeAd)
    }

    func testAdHasNoSessionWhenThePartnerIsInvalid() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [script(), pixel(url: "https://t.example/imp")])
        // OM SDK rejects a partner without a name.
        let wrapper = OpenMeasurementWrapper(partnerName: "")
        wrapper.libraryManager = recorder.wrapper.libraryManager
        nativeAd.measurementWrapper = wrapper

        try assertWorksWithoutSession(nativeAd)
    }

    func testAdHasNoSessionWhenTheServiceScriptIsNotLoaded() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [script(), pixel(url: "https://t.example/imp")])
        let wrapper = OpenMeasurementWrapper()
        wrapper.libraryManager = MockPrebidJSLibraryManager()
        nativeAd.measurementWrapper = wrapper

        try assertWorksWithoutSession(nativeAd)
    }

    // OM SDK works on the main thread only.
    func testAdRegisteredInTheBackgroundHasNoSession() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [script(), pixel(url: "https://t.example/imp")])
        let view = UIView()
        var isRegistered = false

        let registered = expectation(description: "registered")
        DispatchQueue.global().async {
            isRegistered = nativeAd.registerView(view: view, clickableViews: nil)
            registered.fulfill()
        }
        wait(for: [registered], timeout: 10)

        XCTAssertTrue(isRegistered)
        try assertNoSession()
    }

    // MARK: - Impression

    func testMeasuresTheAdAsViewableNativeDisplay() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [script()])
        let view = UIView()

        nativeAd.registerView(view: view, clickableViews: nil)
        waitForEvents([started])

        let configuration = try XCTUnwrap(command("init", ofSession: 0).arguments.first as? [String : AnyHashable])
        XCTAssertEqual(configuration, [
            "creativeType": "nativeDisplay",
            "impressionType": "viewable",
            "impressionOwner": "native",
            "mediaEventsOwner": "none",
            "isolateVerificationScripts": false
        ])
    }

    func testReportsTheImpressionOnce() throws {
        var nativeAd: NativeAd? = try makeNativeAd(eventTrackers: [script()])
        let view = UIView()

        nativeAd?.registerView(view: view, clickableViews: nil)
        nativeAd?.trackImpression()
        nativeAd?.trackImpression()
        nativeAd = nil

        waitForEvents([viewedAndFinished])
    }

    func testReportsTheImpressionTogetherWithThePixels() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [script(), pixel(url: "https://t.example/imp")])
        let view = UIView(frame: CGRect(x: 0, y: 100, width: 300, height: 250))
        showOnScreen(view)

        nativeAd.registerView(view: view, clickableViews: nil)
        waitForEvents([started])
        XCTAssertEqual(requestedURLs, [], "The view has to stay visible for one second first")

        waitForEvents([viewed])
        XCTAssertEqual(requestedURLs, ["https://t.example/imp"])
    }

    // MARK: - End of the session

    func testSessionEndsWithTheAd() throws {
        let view = UIView()
        weak var releasedAd: NativeAd?

        try autoreleasepool {
            let nativeAd = try makeNativeAd(eventTrackers: [script()])
            releasedAd = nativeAd
            nativeAd.registerView(view: view, clickableViews: nil)
        }

        XCTAssertNil(releasedAd, "The session must not keep the ad")
        waitForEvents([finished])
    }

    func testSessionEndsWithTheView() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [script()])
        weak var releasedView: UIView?

        autoreleasepool {
            let view = UIView()
            releasedView = view
            nativeAd.registerView(view: view, clickableViews: nil)
            nativeAd.trackImpression()
        }

        XCTAssertNil(releasedView, "The session must not keep the view")
        waitForEvents([viewedAndFinished])
    }

    func testSessionEndsWhenTheViewShowsAnotherAd() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [script()])
        let nextAd = try makeNativeAd(eventTrackers: [script()])
        let view = UIView()

        nativeAd.registerView(view: view, clickableViews: nil)
        nextAd.registerView(view: view, clickableViews: nil)

        waitForEvents([finished, started])

        nativeAd.trackImpression()
        nextAd.trackImpression()

        waitForEvents([finished, viewed])
    }

    func testSessionEndsWhenTheViewShowsAnAdWithoutScripts() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [script()])
        let nextAd = try makeNativeAd()
        let view = UIView()

        nativeAd.registerView(view: view, clickableViews: nil)
        nextAd.registerView(view: view, clickableViews: nil)

        waitForEvents([finished])
    }

    // The app may release the ad that a view showed before after the view gets the next one.
    func testReleasingThePreviousAdKeepsTheSessionOfTheNextOne() throws {
        var nativeAd: NativeAd? = try makeNativeAd(eventTrackers: [script()])
        let nextAd = try makeNativeAd(eventTrackers: [script()])
        let view = UIView()

        nativeAd?.registerView(view: view, clickableViews: nil)
        nextAd.registerView(view: view, clickableViews: nil)
        nativeAd = nil
        nextAd.trackImpression()

        waitForEvents([finished, viewed])
    }

    // Only an ad that isn't shown expires, so there is no session to end.
    func testExpiredAdGetsNoSession() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [script()], expireInterval: 0.1)
        waitForExpiration(of: nativeAd)

        let view = UIView()
        XCTAssertFalse(nativeAd.registerView(view: view, clickableViews: nil))
        try assertNoSession()
    }

    // An ad whose view went away before the impression can expire. Its session has ended with the view by then.
    func testAdExpiresAfterItsSessionEndedWithTheView() throws {
        var isSessionFinished = false
        let wrapper = MockWrapper()
        wrapper.session?.stopClosure = { isSessionFinished = true }
        let nativeAd = try makeNativeAd(eventTrackers: [script()], expireInterval: 0.1)
        nativeAd.measurementWrapper = wrapper

        autoreleasepool {
            let view = UIView()
            nativeAd.registerView(view: view, clickableViews: nil)
            XCTAssertFalse(isSessionFinished)
        }
        XCTAssertTrue(isSessionFinished, "The session ends with the view and doesn't wait until the ad expires")

        waitForExpiration(of: nativeAd)
        let view = UIView()
        XCTAssertFalse(nativeAd.registerView(view: view, clickableViews: nil))
    }

    // An ad doesn't expire while its view exists, although its bid leaves the cache.
    func testSessionOfAShownAdOutlivesTheCache() throws {
        let delegate = NativeAdExpirationDelegate(expireExpectation: XCTestExpectation())
        let nativeAd = try makeNativeAd(eventTrackers: [script()], expireInterval: 0.1)
        nativeAd.delegate = delegate
        let view = UIView()
        nativeAd.registerView(view: view, clickableViews: nil)

        // The bid of this ad leaves the cache later.
        waitForExpiration(of: try makeNativeAd(expireInterval: 0.5))
        XCTAssertEqual(delegate.expireCallCount, 0)

        nativeAd.trackImpression()
        waitForEvents([viewed])
    }

    // A table view removes the rows that scroll out of the screen and shows them again.
    func testSessionContinuesWhenTheViewLeavesTheWindow() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [script()])
        let view = UIView(frame: CGRect(x: 0, y: 100, width: 300, height: 250))
        showOnScreen(view)

        nativeAd.registerView(view: view, clickableViews: nil)
        view.removeFromSuperview()
        adWindow?.rootViewController?.view.addSubview(view)
        nativeAd.trackImpression()

        waitForEvents([viewed])
    }

    // OM SDK works on the main thread only, but the app may release an ad on any thread.
    func testSessionEndsOnTheMainThreadWhenTheAdIsReleasedInTheBackground() throws {
        let finished = expectation(description: "The session is finished")
        let wrapper = MockWrapper()
        wrapper.session?.stopClosure = {
            XCTAssertTrue(Thread.isMainThread)
            finished.fulfill()
        }
        let view = UIView()
        var nativeAd: NativeAd?
        weak var releasedAd: NativeAd?

        try autoreleasepool {
            nativeAd = try makeNativeAd(eventTrackers: [script()])
            nativeAd?.measurementWrapper = wrapper
            releasedAd = nativeAd
            // The ad removes its gesture recognizers on the thread that releases it. This clickable view is gone by
            // then, so the test doesn't use UIKit in the background.
            nativeAd?.registerView(view: view, clickableViews: [UIView()])
        }
        XCTAssertNil(wrapper.session, "The ad has to take the session")

        DispatchQueue.global().async {
            nativeAd = nil
            XCTAssertNil(releasedAd, "The ad has to be released here and not on the main thread")
        }

        wait(for: [finished], timeout: 10)
    }

    // The same for the session alone, without the cleanup of the ad.
    func testSessionObjectReleasedInTheBackgroundFinishesOnTheMainThread() throws {
        let finished = expectation(description: "The session is finished")
        let wrapper = MockWrapper()
        wrapper.session?.stopClosure = {
            XCTAssertTrue(Thread.isMainThread)
            finished.fulfill()
        }
        let view = UIView()
        var session = NativeAdOMSession(
            view: view,
            verificationParameters: VideoVerificationParameters(),
            wrapper: wrapper
        )
        XCTAssertNotNil(session)

        DispatchQueue.global().async {
            session = nil
        }

        wait(for: [finished], timeout: 10)
    }

    // MARK: - Repeated registration

    func testAdKeepsItsSessionWhenRegisteredAgain() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [script()])
        let nextAd = try makeNativeAd(eventTrackers: [script()])
        let view = UIView()
        let nextView = UIView()

        nativeAd.registerView(view: view, clickableViews: nil)
        nextAd.registerView(view: nextView, clickableViews: nil)
        XCTAssertFalse(nativeAd.registerView(view: view, clickableViews: nil))
        XCTAssertFalse(nativeAd.registerView(view: nextView, clickableViews: nil))
        nativeAd.trackImpression()
        nextAd.trackImpression()

        waitForEvents([viewed, viewed])
    }

    func testAdGetsANewSessionWhenItsViewIsReleasedBeforeTheImpression() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [script()])
        autoreleasepool {
            let view = UIView()
            nativeAd.registerView(view: view, clickableViews: nil)
        }
        let nextView = UIView()

        XCTAssertTrue(nativeAd.registerView(view: nextView, clickableViews: nil))
        nativeAd.trackImpression()

        waitForEvents([finished, viewed])
    }

    // MARK: - Helpers

    /// OM SDK that was never activated. The shared one is active as soon as any test creates a wrapper.
    private class SDKWithFailingActivation: OMIDPrebidorgSDK {
        override func activate() -> Bool { false }
    }

    private class MockWrapper: OpenMeasurementWrapper {
        var session: MockMeasurementSession? = MockMeasurementSession()

        override func initializeNativeDisplaySession(
            _ view: UIView,
            verificationParameters: VideoVerificationParameters
        ) -> OMSession? {
            defer { session = nil }
            return session
        }
    }

    private func script(
        url: String? = "https://v.example/omid.js",
        vendorKey: String? = nil,
        parameters: String? = nil
    ) -> [String : Any] {
        var ext = [String : Any]()
        ext["vendorKey"] = vendorKey
        ext["verification_parameters"] = parameters

        var tracker: [String : Any] = ["event": 555, "method": 2]
        tracker["url"] = url
        tracker["ext"] = ext.isEmpty ? nil : ext
        return tracker
    }

    private func pixel(url: String) -> [String : Any] {
        ["event": 1, "method": 1, "url": url]
    }

    private func makeNativeAd(
        eventTrackers: [[String : Any]]? = nil,
        expireInterval: TimeInterval = CacheManager.cacheManagerExpireInterval
    ) throws -> NativeAd {
        let nativeAd = try NativeAd.makeForTesting(eventTrackers: eventTrackers, expireInterval: expireInterval)

        nativeAd.measurementWrapper = recorder.wrapper
        nativeAd.trackerManager = TrackerManager.makeForTesting(
            executeNetworkRequest: { [weak self] request, completion in
                self?.requestedURLs.append(request.url?.absoluteString ?? "")
                completion(nil)
            },
            scheduleRetryTimer: { Timer(timeInterval: $0, repeats: true, block: $1) },
            scheduleExpirationTimer: { Timer(timeInterval: $0, repeats: false, block: $1) },
            isNetworkReachable: { true }
        )

        return nativeAd
    }

    private func showOnScreen(_ view: UIView) {
        let viewController = UIViewController()
        viewController.view.addSubview(view)
        adWindow = UtilitiesForTesting.showOnScreen(viewController)
    }

    /// Commands arrive asynchronously. Each one is numbered, so an unexpected command before the expected one is seen.
    private func waitForEvents(_ expected: [[String]], file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date() + 30
        while recorder.events != expected, Date() < deadline {
            RunLoop.main.run(until: Date() + 0.01)
        }

        XCTAssertEqual(recorder.events, expected, file: file, line: line)
    }

    /// Waits until the cache drops the bid of an ad that isn't shown, and tells the ad.
    private func waitForExpiration(of nativeAd: NativeAd) {
        let delegate = NativeAdExpirationDelegate(expireExpectation: expectation(description: "The ad expires"))
        nativeAd.delegate = delegate

        withExtendedLifetime(delegate) {
            wait(for: [delegate.expireExpectation], timeout: 10)
        }
    }

    private func command(_ name: String, ofSession index: Int) throws -> OMCommandRecorder.Command {
        try XCTUnwrap(recorder.sessions[index].first { $0.name == name })
    }

    /// The vendor key and the parameters of every script by its URL.
    private func scripts(ofSession index: Int) throws -> [String : [String]] {
        let resources = try XCTUnwrap(command("startSession", ofSession: index).arguments.last as? [String : [String : String]])

        return Dictionary(uniqueKeysWithValues: try resources.values.map { resource in
            (try XCTUnwrap(resource["resourceUrl"]), [resource["vendorKey"], resource["verificationParameters"]].compactMap { $0 })
        })
    }

    private func assertWorksWithoutSession(
        _ nativeAd: NativeAd,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let view = UIView()

        XCTAssertTrue(nativeAd.registerView(view: view, clickableViews: nil), file: file, line: line)
        nativeAd.trackImpression()

        XCTAssertEqual(requestedURLs, ["https://t.example/imp"], file: file, line: line)
        try assertNoSession(file: file, line: line)
    }

    /// Starts and ends another session, to give the commands of an unexpected one the time to arrive.
    private func assertNoSession(file: StaticString = #filePath, line: UInt = #line) throws {
        let view = UIView()
        var otherAd: NativeAd? = try makeNativeAd(eventTrackers: [script()])
        otherAd?.registerView(view: view, clickableViews: nil)
        otherAd = nil

        waitForEvents([finished], file: file, line: line)
    }
}
