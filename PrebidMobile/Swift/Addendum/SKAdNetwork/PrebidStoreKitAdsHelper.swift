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

import UIKit

protocol PrebidSKAdNetworkStoreKitAdsHelperProtocol {
    func start(in adView: UIView)
    func stop()
}

/// Presents StoreKit ads for the clicks on an ad unit's ad, in an ad view or in an interstitial.
/// The kind of ad can change from one request to the next, so it is the start method that decides.
class PrebidStoreKitAdsHelper {
    
    private let adViewHelper: PrebidSKAdNetworkStoreKitAdsHelperProtocol
    private let interstitialHelper: PrebidSKAdNetworkStoreKitAdsHelperProtocol
    
    init(
        adViewHelper: PrebidSKAdNetworkStoreKitAdsHelperProtocol = PrebidStoreKitAdsBannerHelper(),
        interstitialHelper: PrebidSKAdNetworkStoreKitAdsHelperProtocol = PrebidStoreKitAdsInterstitialHelper()
    ) {
        self.adViewHelper = adViewHelper
        self.interstitialHelper = interstitialHelper
    }
    
    func start(inAdView adView: UIView) {
        adViewHelper.start(in: adView)
    }
    
    func start(inInterstitialOf window: UIWindow) {
        interstitialHelper.start(in: window)
    }
    
    func stop() {
        adViewHelper.stop()
        interstitialHelper.stop()
    }
}
