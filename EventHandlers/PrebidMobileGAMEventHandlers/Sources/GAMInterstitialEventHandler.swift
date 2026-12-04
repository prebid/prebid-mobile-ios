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
public class GAMInterstitialEventHandler :
    NSObject,
    InterstitialEventHandlerProtocol,
    GoogleMobileAds.FullScreenContentDelegate,
    GoogleMobileAds.AppEventDelegate {
    
    // MARK: - Internal Properties
    
    var requestInterstitial:    GAMInterstitialAdWrapper?
    var proxyInterstitial:      GAMInterstitialAdWrapper?
    var embeddedInterstitial:   GAMInterstitialAdWrapper?
   
    var adSizes = [CGSize]()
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
    
    // MARK: - PBMInterstitialAd
    
    public weak var loadingDelegate: InterstitialEventLoadingDelegate?
    
    public weak var interactionDelegate: InterstitialEventInteractionDelegate?
    
    public var isReady: Bool {
        if let _ = requestInterstitial {
            return false
        }
        
        guard let _ = embeddedInterstitial ?? proxyInterstitial else {
            return false
        }
        
        return true
    }
            
    public func show(from controller: UIViewController?) {
        guard let controller = controller,
              let interstitial = embeddedInterstitial else {
            // The ad unit has already reported willPresentAd and waits for a dismiss
            // before it shows another ad.
            interactionDelegate?.didDismissAd()
            return
        }
        
        interstitial.present(from: controller)
    }
    
    public func requestAd(with bidResponse: BidResponse?) {
        guard let currentInterstitialAd = GAMInterstitialAdWrapper(adUnitID: adUnitID),
              let request = GAMRequestWrapper() else {
            let error = GAMEventHandlerError.gamClassesNotFound
            GAMUtils.log(error: error)
            loadingDelegate?.failed(with: error)
            return
        }
        
        if let _ = requestInterstitial,
           let _ = proxyInterstitial {
            // Request in progress
            return;
        }

        requestInterstitial = currentInterstitialAd
            
        if let bidResponse = bidResponse {
            isExpectingAppEvent = bidResponse.winningBid != nil
        }

        GAMUtils.configureRequest(
            request,
            bidResponse: bidResponse,
            adManagerRequestConfiguration: adManagerRequestConfiguration
        )
        
        currentInterstitialAd.appEventDelegate = self
        
        currentInterstitialAd.load(request: request, completion:{ [weak self] ad, error in
            if let error = error {
                self?.interstitial(didFailToReceive: ad, error: error)
                return
            }
            
            self?.interstitial(didReceive: ad)
        })
    }
    
    // MARK: - GADAppEventDelegate
    
    func interstitial(didReceive ad: GAMInterstitialAdWrapper) {
        if requestInterstitial === ad {
            // The wrapper forwards the delegate to the GMA ad, which exists only after the load.
            ad.fullScreenContentDelegate = self
            primaryAdReceived()
        }
    }

    func interstitial(didFailToReceive ad: GAMInterstitialAdWrapper, error: Error) {
        if requestInterstitial === ad {
            requestInterstitial = nil
            forgetCurrentInterstitial()
            loadingDelegate?.failed(with: error)
        }
    }
    
    public func adView(
        _ interstitialAd: GoogleMobileAds.InterstitialAd,
        didReceiveAppEvent name: String,
        with info: String?
    ) {
        if requestInterstitial?.interstitialAd === interstitialAd &&
            name == Constants.appEventValue {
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
        Log.error("GAM interstitial ad failed to present, reporting it as dismissed: \(error.localizedDescription)")
        // The ad unit has already reported willPresentAd and waits for a dismiss
        // before it shows another ad.
        interactionDelegate?.didDismissAd()
    }
    
    func appEventDetected() {
        if let interstitial = requestInterstitial, isExpectingAppEvent {
            if let _ = appEventTimer {
                appEventTimer?.invalidate()
                appEventTimer = nil
            }
            
            isExpectingAppEvent = false
            forgetCurrentInterstitial()
            
            proxyInterstitial = interstitial
            
            loadingDelegate?.prebidDidWin()
        }
        
        requestInterstitial = nil
    }
    
    func forgetCurrentInterstitial() {
        embeddedInterstitial = nil
        proxyInterstitial = nil
    }
    
    func primaryAdReceived() {
        if isExpectingAppEvent {
            if let _ = appEventTimer {
                return
            }
            
            requestInterstitial?.appEventDelegate = self
            
            appEventTimer = Timer.scheduledTimer(timeInterval: Constants.appEventTimeout,
                                                 target: self,
                                                 selector: #selector(appEventTimedOut),
                                                 userInfo: nil,
                                                 repeats: false)
        } else {
            let interstitial = requestInterstitial
            requestInterstitial = nil
            
            forgetCurrentInterstitial()
            embeddedInterstitial = interstitial
            
            loadingDelegate?.adServerDidWin()
        }
    }
    
    @objc func appEventTimedOut() {
        let interstitial = requestInterstitial
        requestInterstitial = nil
        
        forgetCurrentInterstitial()
        embeddedInterstitial = interstitial
        
        isExpectingAppEvent = false
        
        appEventTimer = nil
        
        loadingDelegate?.adServerDidWin()
    }
}
