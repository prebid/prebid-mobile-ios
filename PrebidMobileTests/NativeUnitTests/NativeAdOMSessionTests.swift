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
            ["event": 1, "method": 2, "url": "https://t.example/tracker.js"],
            pixel(url: "https://t.example/imp")
        ]))
    }

    func testAdHasNoSessionWhenOMSDKIsInactive() throws {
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

    func testSessionEndsWhenTheAdExpires() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [script()])
        autoreleasepool {
            let view = UIView()
            nativeAd.registerView(view: view, clickableViews: nil)
        }

        nativeAd.cacheExpired()
        waitForEvents([finished])

        let view = UIView()
        XCTAssertFalse(nativeAd.registerView(view: view, clickableViews: nil))
        XCTAssertEqual(recorder.events, [finished])
    }

    // An ad doesn't expire while the app shows it.
    func testSessionOfAShownAdOutlivesTheCache() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [script()])
        let view = UIView()

        nativeAd.registerView(view: view, clickableViews: nil)
        nativeAd.cacheExpired()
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
    func testSessionReleasedInTheBackgroundEndsOnTheMainThread() throws {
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

    private func makeNativeAd(eventTrackers: [[String : Any]]? = nil) throws -> NativeAd {
        let nativeAd = try NativeAd.makeForTesting(eventTrackers: eventTrackers)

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
        let deadline = Date() + 10
        while recorder.events != expected, Date() < deadline {
            RunLoop.main.run(until: Date() + 0.01)
        }

        XCTAssertEqual(recorder.events, expected, file: file, line: line)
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
