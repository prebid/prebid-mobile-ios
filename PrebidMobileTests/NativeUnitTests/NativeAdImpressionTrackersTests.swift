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

private class ImpressionDelegate: NSObject, NativeAdEventDelegate {
    private(set) var impressionCount = 0
    var onImpression: (() -> Void)?

    func adDidLogImpression(ad: NativeAd) {
        impressionCount += 1
        onImpression?()
    }
}

class NativeAdImpressionTrackersTests: XCTestCase {

    private var requestedURLs = [String]()
    private var requestError: Error?
    private var isNetworkReachable = true
    private var adWindow: UIWindow?

    override func setUp() {
        super.setUp()

        requestedURLs = []
        requestError = nil
        isNetworkReachable = true
    }

    override func tearDown() {
        adWindow?.isHidden = true
        adWindow = nil

        super.tearDown()
    }

    // MARK: - eventtrackers

    func testFiresOnlyImageTrackersForMeasuredEvents() throws {
        var trackers = [[String : Any]]()
        for event in [1, 2, 3, 4, 500, 555] {
            for method in [1, 2, 500] {
                trackers.append(tracker(event: event, method: method, url: "https://t.example/event\(event)/method\(method)"))
            }
        }

        try makeNativeAd(eventTrackers: trackers).trackImpression()

        XCTAssertEqual(requestedURLs, ["https://t.example/event1/method1", "https://t.example/event2/method1"])
    }

    func testTrackerWithoutEventOrMethodIsAnImpressionPixel() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [
            tracker(url: "https://t.example/no-fields"),
            tracker(event: 1, url: "https://t.example/no-method"),
            tracker(method: 1, url: "https://t.example/no-event")
        ])

        nativeAd.trackImpression()

        XCTAssertEqual(requestedURLs, [
            "https://t.example/no-fields",
            "https://t.example/no-method",
            "https://t.example/no-event"
        ])
    }

    func testMissingFieldDoesNotMakeAnUnsupportedTrackerAPixel() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [
            tracker(method: 2, url: "https://t.example/no-event.js"),
            tracker(event: 3, url: "https://t.example/no-method")
        ])

        nativeAd.trackImpression()

        XCTAssertEqual(requestedURLs, [])
    }

    func testTrackerWithoutURLIsSkipped() throws {
        let nativeAd = try makeNativeAd(
            eventTrackers: [
                tracker(event: 1, method: 1),
                tracker(event: 1, method: 1, url: ""),
                tracker(event: 1, method: 1, url: "https://t.example/imp")
            ],
            impTrackers: [""]
        )

        nativeAd.trackImpression()

        XCTAssertEqual(requestedURLs, ["https://t.example/imp"])
    }

    // A URL may hold tokens, and the price of the bid replaces its macro in any part of the URL.
    func testLogOfASkippedTrackerHasOnlyTheHostOfItsURL() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [
            tracker(event: 3, method: 1, url: "https://secret:secret@t.example/secret/${AUCTION_PRICE}?p=${AUCTION_PRICE}&t=secret#secret"),
            tracker(event: 1, method: 2, url: "secret.js?p=${AUCTION_PRICE}"),
            tracker(event: 4, method: 1)
        ])

        let log = withExtendedLifetime(LogToFileLock()) {
            XCTAssertEqual(nativeAd.impressionTrackerURLs(), [])
            return Log.getLogFileAsString() ?? ""
        }

        let messages = log.components(separatedBy: .newlines).compactMap { line in
            line.range(of: "Skipping native event tracker").map { String(line[$0.lowerBound...]) }
        }
        XCTAssertEqual(messages, [
            "Skipping native event tracker (event 3, method 1, host t.example)",
            "Skipping native event tracker (event 1, method 2, host unknown)",
            "Skipping native event tracker (event 4, method 1, host unknown)"
        ], "Log: \(log)")
        XCTAssertFalse(log.contains("secret"), "Log: \(log)")
    }

    // MARK: - imptrackers

    func testFiresEveryImpTracker() throws {
        let nativeAd = try makeNativeAd(impTrackers: ["https://t.example/legacy1", "https://t.example/legacy2"])

        nativeAd.trackImpression()

        XCTAssertEqual(requestedURLs, ["https://t.example/legacy1", "https://t.example/legacy2"])
    }

    func testSameURLFiresOnce() throws {
        let nativeAd = try makeNativeAd(
            eventTrackers: [
                tracker(event: 1, method: 1, url: "https://t.example/imp"),
                tracker(event: 2, method: 1, url: "https://t.example/imp")
            ],
            impTrackers: ["https://t.example/imp", "https://t.example/other"]
        )

        nativeAd.trackImpression()

        XCTAssertEqual(requestedURLs, ["https://t.example/imp", "https://t.example/other"])
    }

    func testImpTrackerFiresWhenTheEventTrackerWithTheSameURLIsSkipped() throws {
        let nativeAd = try makeNativeAd(
            eventTrackers: [tracker(event: 3, method: 1, url: "https://t.example/imp")],
            impTrackers: ["https://t.example/imp"]
        )

        nativeAd.trackImpression()

        XCTAssertEqual(requestedURLs, ["https://t.example/imp"])
    }

    // MARK: - ${AUCTION_PRICE}

    func testReplacesAuctionPriceInBothFields() throws {
        let nativeAd = try makeNativeAd(
            eventTrackers: [tracker(event: 1, method: 1, url: "https://t.example/imp?p=${AUCTION_PRICE}")],
            impTrackers: ["https://t.example/legacy?p=${AUCTION_PRICE}", "https://t.example/imp?p=${AUCTION_PRICE}"]
        )

        nativeAd.trackImpression()

        XCTAssertEqual(requestedURLs, ["https://t.example/imp?p=1.25", "https://t.example/legacy?p=1.25"])
    }

    // MARK: - adDidLogImpression

    func testReportsOneImpressionForSeveralTrackers() throws {
        let nativeAd = try makeNativeAd(
            eventTrackers: [
                tracker(event: 1, method: 1, url: "https://t.example/imp"),
                tracker(event: 2, method: 1, url: "https://t.example/mrc50")
            ],
            impTrackers: ["https://t.example/legacy"]
        )

        XCTAssertEqual(impressionCount(of: nativeAd), 1)
        XCTAssertEqual(requestedURLs.count, 3)
    }

    func testTracksTheImpressionOnce() throws {
        let nativeAd = try makeNativeAd(impTrackers: ["https://t.example/legacy"])
        let delegate = ImpressionDelegate()
        nativeAd.delegate = delegate

        nativeAd.trackImpression()
        nativeAd.trackImpression()

        XCTAssertEqual(delegate.impressionCount, 1)
        XCTAssertEqual(requestedURLs, ["https://t.example/legacy"])
    }

    func testReportsTheImpressionOfAnAdWithOnlyImpTrackers() throws {
        let nativeAd = try makeNativeAd(impTrackers: ["https://t.example/legacy1", "https://t.example/legacy2"])

        XCTAssertEqual(impressionCount(of: nativeAd), 1)
    }

    func testReportsTheImpressionOfAnAdWithOnlySkippedTrackers() throws {
        let nativeAd = try makeNativeAd(eventTrackers: [tracker(event: 1, method: 2, url: "https://t.example/tracker.js")])

        XCTAssertEqual(impressionCount(of: nativeAd), 1)
        XCTAssertEqual(requestedURLs, [])
    }

    func testReportsTheImpressionOfAnAdWithoutTrackers() throws {
        XCTAssertEqual(impressionCount(of: try makeNativeAd()), 1)
        XCTAssertEqual(requestedURLs, [])
    }

    func testReportsTheImpressionWhenPixelRequestsFail() throws {
        requestError = URLError(.timedOut)
        let nativeAd = try makeNativeAd(impTrackers: ["https://t.example/legacy1", "https://t.example/legacy2"])

        XCTAssertEqual(impressionCount(of: nativeAd), 1)
        XCTAssertEqual(requestedURLs.count, 2)
    }

    func testReportsTheImpressionWhenTheNetworkIsUnreachable() throws {
        isNetworkReachable = false
        let nativeAd = try makeNativeAd(impTrackers: ["https://t.example/legacy1", "https://t.example/legacy2"])

        XCTAssertEqual(impressionCount(of: nativeAd), 1)
        XCTAssertEqual(requestedURLs, [])
    }

    // MARK: - Viewability

    func testRegisteredViewOnScreenTracksTheImpression() throws {
        let nativeAd = try makeNativeAd(
            eventTrackers: [
                tracker(event: 1, method: 1, url: "https://t.example/imp"),
                tracker(event: 3, method: 1, url: "https://t.example/mrc100")
            ],
            impTrackers: ["https://t.example/legacy"]
        )
        let impression = expectation(description: "adDidLogImpression called")
        let delegate = ImpressionDelegate()
        delegate.onImpression = impression.fulfill
        nativeAd.delegate = delegate

        let viewController = UIViewController()
        let adView = UIView(frame: CGRect(x: 0, y: 100, width: 300, height: 250))
        viewController.view.addSubview(adView)
        adWindow = UtilitiesForTesting.showOnScreen(viewController)
        XCTAssertEqual(adView.bounds.size, CGSize(width: 300, height: 250))

        XCTAssertTrue(nativeAd.registerView(view: adView, clickableViews: nil))
        XCTAssertEqual(requestedURLs, [], "The view has to stay visible for one second first")

        wait(for: [impression], timeout: 10)

        XCTAssertEqual(requestedURLs, ["https://t.example/imp", "https://t.example/legacy"])
        XCTAssertEqual(delegate.impressionCount, 1)
    }

    // MARK: - Helpers

    private func impressionCount(of nativeAd: NativeAd) -> Int {
        let delegate = ImpressionDelegate()
        nativeAd.delegate = delegate

        nativeAd.trackImpression()

        return delegate.impressionCount
    }

    private func tracker(event: Int? = nil, method: Int? = nil, url: String? = nil) -> [String : Any] {
        var tracker = [String : Any]()
        tracker["event"] = event
        tracker["method"] = method
        tracker["url"] = url
        return tracker
    }

    /// Creates the ad from a cached bid of 1.25, as the SDK does, with a tracker manager that records requests.
    private func makeNativeAd(
        eventTrackers: [[String : Any]]? = nil,
        impTrackers: [String]? = nil
    ) throws -> NativeAd {
        var markup: [String : Any] = [
            "assets": [["title": ["text": "title"]]],
            "link": ["url": "https://t.example/click"]
        ]
        markup["eventtrackers"] = eventTrackers
        markup["imptrackers"] = impTrackers

        let bid: [String : Any] = [
            "id": "bid-id",
            "impid": "imp-id",
            "price": 1.25,
            "adm": try jsonString(markup)
        ]
        let cacheId = try XCTUnwrap(CacheManager.shared.save(content: jsonString(bid)))
        let nativeAd = try XCTUnwrap(NativeAd.create(cacheId: cacheId))

        nativeAd.trackerManager = TrackerManager.makeForTesting(
            executeNetworkRequest: { [weak self] request, completion in
                self?.requestedURLs.append(request.url?.absoluteString ?? "")
                completion(self?.requestError)
            },
            scheduleRetryTimer: { Timer(timeInterval: $0, repeats: true, block: $1) },
            scheduleExpirationTimer: { Timer(timeInterval: $0, repeats: false, block: $1) },
            isNetworkReachable: { [weak self] in self?.isNetworkReachable ?? false }
        )

        return nativeAd
    }

    private func jsonString(_ object: [String : Any]) throws -> String {
        try XCTUnwrap(String(data: JSONSerialization.data(withJSONObject: object), encoding: .utf8))
    }
}
