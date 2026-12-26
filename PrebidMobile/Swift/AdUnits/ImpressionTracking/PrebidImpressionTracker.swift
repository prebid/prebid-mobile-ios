/*   Copyright 2018-2024 Prebid.org, Inc.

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

import UIKit

/// Tracks the impression of an ad unit's latest bid, in an ad view or in an interstitial.
/// The kind of ad can change from one request to the next, so it is the start method that decides.
/// Both trackers get the bid, because it can come before or after the start.
class PrebidImpressionTracker {
    
    /// Payload for impression trackers.
    struct Payload {
        
        /// seatbid.bid.ext.prebid.targeting.hb_cache_id.
        /// Used to identify if SDK found Prebid creative.
        let cacheID: String?
    }
    
    private let adViewTracker: PrebidImpressionTrackerProtocol
    private let interstitialTracker: PrebidImpressionTrackerProtocol
    
    init(
        adViewTracker: PrebidImpressionTrackerProtocol = BannerViewImpressionTracker(),
        interstitialTracker: PrebidImpressionTrackerProtocol = InterstitialImpressionTracker()
    ) {
        self.adViewTracker = adViewTracker
        self.interstitialTracker = interstitialTracker
    }
    
    func register(payload: PrebidImpressionTracker.Payload) {
        adViewTracker.register(payload: payload)
        interstitialTracker.register(payload: payload)
    }
    
    func register(eventManager: EventManager) {
        adViewTracker.register(eventManager: eventManager)
        interstitialTracker.register(eventManager: eventManager)
    }
    
    func start(inAdView adView: UIView) {
        DispatchQueue.main.async {
            self.adViewTracker.start(in: adView)
        }
    }
    
    func start(inInterstitialOf window: UIWindow) {
        DispatchQueue.main.async {
            self.interstitialTracker.start(in: window)
        }
    }
    
    func stop() {
        adViewTracker.stop()
        interstitialTracker.stop()
    }
}
