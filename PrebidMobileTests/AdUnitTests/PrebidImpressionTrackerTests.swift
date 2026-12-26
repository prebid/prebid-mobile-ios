/*   Copyright 2018-2024 Prebid.org, Inc.
 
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

final class PrebidImpressionTrackerTests: XCTestCase {
    
    private let adViewTracker = ImpressionTrackerSpy()
    private let interstitialTracker = ImpressionTrackerSpy()
    
    private lazy var tracker = PrebidImpressionTracker(
        adViewTracker: adViewTracker,
        interstitialTracker: interstitialTracker
    )
    
    func testStartInAdView_startsTheAdViewTracker() {
        let adView = UIView()
        
        tracker.start(inAdView: adView)
        waitForMainQueue()
        
        XCTAssertEqual(adViewTracker.startedViews, [adView])
        XCTAssertEqual(interstitialTracker.startedViews, [])
    }
    
    func testStartInInterstitial_startsTheInterstitialTracker() {
        let window = UIWindow()
        
        tracker.start(inInterstitialOf: window)
        waitForMainQueue()
        
        XCTAssertEqual(interstitialTracker.startedViews, [window])
        XCTAssertEqual(adViewTracker.startedViews, [])
    }
    
    // The bid response can come before the tracker is started, and the ad unit can be used for both kinds of ads.
    func testBothTrackersGetTheBid() {
        let eventManager = EventManager()
        
        tracker.register(payload: PrebidImpressionTracker.Payload(cacheID: "cache-id"))
        tracker.register(eventManager: eventManager)
        
        for spy in [adViewTracker, interstitialTracker] {
            XCTAssertEqual(spy.payload?.cacheID, "cache-id")
            XCTAssertTrue(spy.eventManager === eventManager)
        }
    }
    
    func testStop_stopsBothTrackers() {
        tracker.stop()
        
        XCTAssertEqual(adViewTracker.stopCount, 1)
        XCTAssertEqual(interstitialTracker.stopCount, 1)
    }
    
    // MARK: - StoreKit ads
    
    func testStoreKitAdsHelper_startsTheHelperOfTheAd() {
        let adViewHelper = StoreKitAdsHelperSpy()
        let interstitialHelper = StoreKitAdsHelperSpy()
        let helper = PrebidStoreKitAdsHelper(adViewHelper: adViewHelper, interstitialHelper: interstitialHelper)
        let adView = UIView()
        let window = UIWindow()
        
        helper.start(inAdView: adView)
        XCTAssertEqual(adViewHelper.startedViews, [adView])
        XCTAssertEqual(interstitialHelper.startedViews, [])
        
        helper.start(inInterstitialOf: window)
        XCTAssertEqual(adViewHelper.startedViews, [adView])
        XCTAssertEqual(interstitialHelper.startedViews, [window])
        
        helper.stop()
        XCTAssertEqual(adViewHelper.stopCount, 1)
        XCTAssertEqual(interstitialHelper.stopCount, 1)
    }
    
    // MARK: - Helpers
    
    private func waitForMainQueue() {
        let done = expectation(description: "The main queue is drained")
        DispatchQueue.main.async { done.fulfill() }
        wait(for: [done], timeout: 10)
    }
}

private class ImpressionTrackerSpy: PrebidImpressionTrackerProtocol {
    
    private(set) var startedViews = [UIView]()
    private(set) var stopCount = 0
    private(set) var payload: PrebidImpressionTracker.Payload?
    private(set) var eventManager: EventManager?
    
    func start(in view: UIView) {
        startedViews.append(view)
    }
    
    func stop() {
        stopCount += 1
    }
    
    func register(payload: PrebidImpressionTracker.Payload) {
        self.payload = payload
    }
    
    func register(eventManager: EventManager) {
        self.eventManager = eventManager
    }
}

private class StoreKitAdsHelperSpy: PrebidSKAdNetworkStoreKitAdsHelperProtocol {
    
    private(set) var startedViews = [UIView]()
    private(set) var stopCount = 0
    
    func start(in adView: UIView) {
        startedViews.append(adView)
    }
    
    func stop() {
        stopCount += 1
    }
}
