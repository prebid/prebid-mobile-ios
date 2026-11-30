/*   Copyright 2018-2021 Prebid.org, Inc.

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

import Foundation
import GoogleMobileAds

import PrebidMobile

@objcMembers
public class GAMRewardedAdEventHandler :
    NSObject,
    RewardedEventHandlerProtocol,
    GoogleMobileAds.FullScreenContentDelegate,
    GoogleMobileAds.AdMetadataDelegate {
    
    // MARK: - Internal Properties
    
    var requestRewarded : GADRewardedAdWrapper?
    var proxyRewarded   : GADRewardedAdWrapper?
    var embeddedRewarded: GADRewardedAdWrapper?
    
    var isExpectingAppEvent = false
    
    var appEventTimer: Timer?
    
    // MARK: - Public Properties
    
    public let adUnitID: String

    /// A closure called with the `AdManagerRequest` before each ad load.
    /// Use this to configure request properties such as `publisherProvidedID`,
    /// `categoryExclusions`, `customTargeting`, etc.
    ///
    /// Note: Any `customTargeting` set via this closure will be merged with
    /// bid response targeting. Bid response targeting takes priority on conflicts.
    public var adManagerRequestConfiguration: ((AdManagerRequest) -> Void)?

    // MARK: - Public Methods
    
    public init(adUnitID: String) {
        self.adUnitID = adUnitID
    }
    
    // MARK: - GADAdMetadataDelegate
    
    public func adMetadataDidChange(_ ad: GoogleMobileAds.AdMetadataProvider) {
        let metadata = ad.adMetadata?[GADAdMetadataKey(rawValue: "AdTitle")] as? String
        if requestRewarded?.rewardedAd === ad && metadata == Constants.appEventValue {
            appEventDetected()
        }
    }
    
    // MARK: - GADFullScreenContentDelegate
    
    public func adDidDismissFullScreenContent(_ ad: GoogleMobileAds.FullScreenPresentingAd) {
        interactionDelegate?.didDismissAd()
    }
    
    public func ad(
        _ ad: GoogleMobileAds.FullScreenPresentingAd,
        didFailToPresentFullScreenContentWithError error: Error
    ) {
        Log.error("GAM rewarded ad failed to present, reporting it as dismissed: \(error.localizedDescription)")
        // The ad unit has already reported willPresentAd and waits for a dismiss
        // before it shows another ad.
        interactionDelegate?.didDismissAd()
    }
    
    // MARK: - RewardedEventHandlerProtocol
    
    // This is  a very dirty hack based on dynamic properties of Objc Object.
    // Need to rewrite Interstitial ad loader to swift and find out how to pass the reward
    public weak var loadingDelegate: InterstitialEventLoadingDelegate?
    public weak var interactionDelegate: RewardedEventInteractionDelegate?
    
    // MARK: - Public Methods
    
    public var isReady: Bool {
        if requestRewarded != nil {
            return false
        }
        
        if let _ = embeddedRewarded ?? proxyRewarded {
            return true
        }
        
        return false
    }
    
    public func show(from controller: UIViewController?) {
        guard let ad = embeddedRewarded,
              let controller = controller else {
            // The ad unit has already reported willPresentAd and waits for a dismiss
            // before it shows another ad.
            interactionDelegate?.didDismissAd()
            return
        }
        
        ad.present(from: controller, userDidEarnRewardHandler: {
            // Do nothing
        } )
    }
    
    public func requestAd(with bidResponse: BidResponse?) {
        guard let currentRequestRewarded = GADRewardedAdWrapper(adUnitID: adUnitID),
              let request = GAMRequestWrapper() else {
            let error = GAMEventHandlerError.gamClassesNotFound
            GAMUtils.log(error: error)
            loadingDelegate?.failed(with: error)
            return
        }

        if let _ = requestRewarded {
            // request to primaryAdServer in progress
            return;
        }
        
        // The loaded ad stays until this request's result replaces or clears it,
        // so show(from:) during a reload still presents it.
        requestRewarded = currentRequestRewarded
        
        if let bidResponse = bidResponse {
            isExpectingAppEvent = (bidResponse.winningBid != nil)
        }
            
        GAMUtils.configureRequest(
            request,
            bidResponse: bidResponse,
            adManagerRequestConfiguration: adManagerRequestConfiguration
        )
              
        currentRequestRewarded.load(request: request) { [weak self] (prebidGADRewardedAd, error) in
            if let error = error {
                self?.rewardedAdDidFail(currentRequestRewarded, error: error)
            }
            
            if let ad = prebidGADRewardedAd {
                self?.requestRewarded?.adMetadataDelegate = self
                self?.requestRewarded?.fullScreenContentDelegate = self
                self?.rewardedAd(didReceive: ad)
            }
        }
    }
    
    // MARK: - PBMGADRewardedAd loading callbacks

    func rewardedAd(didReceive ad: GADRewardedAdWrapper) {
        if requestRewarded === ad {
            primaryAdReceived()
        }
    }
    
    func rewardedAdDidFail(_ ad: GADRewardedAdWrapper, error: Error) {
        if requestRewarded === ad {
            requestRewarded = nil
            forgetCurrentRewarded()
            loadingDelegate?.failed(with: error)
        }
    }
    
    func primaryAdReceived() {
        if isExpectingAppEvent {
            if appEventTimer != nil {
                return
            }
            
            appEventTimer = Timer.scheduledTimer(timeInterval: Constants.appEventTimeout,
                                                 target: self,
                                                 selector: #selector(appEventTimedOut),
                                                 userInfo: nil,
                                                 repeats: false)
        } else {
            let rewarded = requestRewarded
            requestRewarded = nil
            forgetCurrentRewarded()
            
            embeddedRewarded = rewarded
            interactionDelegate?.userDidEarnReward(rewarded?.reward?.toPrebidReward())
            loadingDelegate?.adServerDidWin()
        }
    }
    
    func forgetCurrentRewarded() {
        embeddedRewarded = nil
        proxyRewarded = nil
    }
    
    @objc func appEventTimedOut() {
        let rewarded = requestRewarded
        requestRewarded = nil
        forgetCurrentRewarded()
        
        embeddedRewarded = rewarded
        isExpectingAppEvent = false
        appEventTimer?.invalidate()
        appEventTimer = nil
        
        interactionDelegate?.userDidEarnReward(rewarded?.reward?.toPrebidReward())
        loadingDelegate?.adServerDidWin()
    }
    
    func appEventDetected() {
        let rewarded = requestRewarded
        requestRewarded = nil
        
        if isExpectingAppEvent {
            if let _ = appEventTimer {
                appEventTimer?.invalidate()
                appEventTimer = nil
            }
            
            isExpectingAppEvent = false
            
            forgetCurrentRewarded()
            proxyRewarded = rewarded
            
            loadingDelegate?.prebidDidWin()
        }
    }
}
