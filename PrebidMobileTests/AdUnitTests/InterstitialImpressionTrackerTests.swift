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
import WebKit
@testable import PrebidMobile

final class InterstitialImpressionTrackerTests: XCTestCase {
    
    private let cacheID = "d4c70397-e145-4fd6-b57e-70937e42b4ed"
    private let otherCacheID = "0f1e2d3c-e145-4fd6-b57e-70937e42b4ed"
    
    private var eventTracker: EventTrackerSpy!
    private var tracker: InterstitialImpressionTracker!
    
    override func setUp() {
        super.setUp()
        
        eventTracker = EventTrackerSpy()
        
        let eventManager = EventManager()
        eventManager.registerTracker(eventTracker)
        
        tracker = InterstitialImpressionTracker()
        tracker.register(payload: PrebidImpressionTracker.Payload(cacheID: cacheID))
        tracker.register(eventManager: eventManager)
    }
    
    override func tearDown() {
        tracker = nil
        eventTracker = nil
        
        super.tearDown()
    }
    
    func testExposedPrebidCreativeTracksImpression() {
        let webView = CreativeWebView(cacheID: cacheID)
        
        tracker.trackImpression(in: adView(with: webView))
        XCTAssertEqual(eventTracker.events, [])
        
        webView.completeScript()
        XCTAssertEqual(eventTracker.events, [.impression])
    }
    
    func testCreativeOfAnotherBidDoesNotTrackImpression() {
        let webView = CreativeWebView(cacheID: otherCacheID)
        
        tracker.trackImpression(in: adView(with: webView))
        webView.completeScript()
        
        XCTAssertEqual(eventTracker.events, [])
    }
    
    func testImpressionOfOneBidIsTrackedOnce() {
        for _ in 1...2 {
            let webView = CreativeWebView(cacheID: cacheID)
            
            tracker.trackImpression(in: adView(with: webView))
            webView.completeScript()
        }
        
        XCTAssertEqual(eventTracker.events, [.impression])
    }
    
    func testImpressionOfTheNextBidIsTracked() {
        for nextCacheID in [cacheID, otherCacheID] {
            let webView = CreativeWebView(cacheID: nextCacheID)
            
            tracker.register(payload: PrebidImpressionTracker.Payload(cacheID: nextCacheID))
            tracker.trackImpression(in: adView(with: webView))
            webView.completeScript()
        }
        
        XCTAssertEqual(eventTracker.events, [.impression, .impression])
    }
    
    // The ad unit stops its tracker when it is deallocated.
    func testStopWhileTheCreativeIsBeingReadDropsTheImpression() {
        let webView = CreativeWebView(cacheID: cacheID)
        
        tracker.trackImpression(in: adView(with: webView))
        tracker.stop()
        webView.completeScript()
        
        XCTAssertEqual(eventTracker.events, [])
    }
    
    // MARK: - Helpers
    
    private func adView(with webView: WKWebView) -> UIView {
        let view = UIView()
        view.addSubview(webView)
        return view
    }
}

/// Returns the creative's HTML when the test says so, without loading a page.
private class CreativeWebView: WKWebView {
    
    private let html: String
    private var completion: ((Any?, Error?) -> Void)?
    
    init(cacheID: String) {
        html = "<script>var targeting = {\"hb_cache_id\": \"\(cacheID)\"};</script>"
        super.init(frame: .zero, configuration: WKWebViewConfiguration())
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func evaluateJavaScript(
        _ javaScriptString: String,
        completionHandler: (@MainActor @Sendable (Any?, Error?) -> Void)? = nil
    ) {
        completion = completionHandler
    }
    
    func completeScript(file: StaticString = #filePath, line: UInt = #line) {
        guard let completion else {
            return XCTFail("The tracker did not read the creative", file: file, line: line)
        }
        
        self.completion = nil
        completion(html, nil)
    }
}

private class EventTrackerSpy: NSObject, EventTrackerProtocol {
    
    private(set) var events = [TrackingEvent]()
    
    func trackEvent(_ event: TrackingEvent) {
        events.append(event)
    }
    
    func trackVideoAdLoaded(_ parameters: VideoVerificationParameters) {}
    
    func trackStartVideo(duration: TimeInterval, volume: Double) {}
    
    func trackVolumeChanged(playerVolume: Double, deviceVolume: Double) {}
}
