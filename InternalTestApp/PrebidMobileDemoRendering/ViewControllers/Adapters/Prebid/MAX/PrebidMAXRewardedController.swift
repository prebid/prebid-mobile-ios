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

import UIKit
import AppLovinSDK
import PrebidMobile
import PrebidMobileMAXAdapters

class PrebidMAXRewardedController: NSObject, AdaptedController, PrebidConfigurableController {
    
    var prebidConfigId: String = ""
    var storedAuctionResponse: String?
    var useSampleCustomRenderer = false
    
    var maxAdUnitId = ""
    
    // Custom video configuration
    var isVideoProgressIndicatorVisible: Bool?
    
    private var adUnit: MediationRewardedAdUnit?
    private var mediationDelegate: MAXMediationRewardedUtils?
    private var sampleCustomRenderer: SampleRenderer?
    
    private var rewarded: MARewardedAd?
    
    private weak var adapterViewController: AdapterViewController?
    
    private let fetchDemandFailedButton = EventReportContainer()
    
    private let didLoadAdButton = EventReportContainer()
    private let didFailToLoadAdForAdUnitIdentifierButton = EventReportContainer()
    private let didFailToDisplayButton = EventReportContainer()
    private let didDisplayAdButton = EventReportContainer()
    private let didHideAdButton = EventReportContainer()
    private let didClickAdButton = EventReportContainer()
    private let didRewardUserButton = EventReportContainer()
    
    private let configIdLabel = UILabel()
    
    // MARK: - AdaptedController
    
    required init(rootController: AdapterViewController) {
        self.adapterViewController = rootController
        super.init()
        
        setupAdapterController()
    }
    
    deinit {
        if let sampleCustomRenderer = sampleCustomRenderer {
            Prebid.unregister(sampleCustomRenderer, as: .renderer)
        }
    }

    func configurationController() -> BaseConfigurationController? {
        return BaseConfigurationController(controller: self)
    }
    
    func loadAd() {
        registerSampleCustomRendererIfNeeded()

        configIdLabel.isHidden = false
        configIdLabel.text = "Config ID: \(prebidConfigId)"
        
        rewarded = MARewardedAd.shared(withAdUnitIdentifier: maxAdUnitId)
        rewarded?.delegate = self
        
        mediationDelegate = MAXMediationRewardedUtils(rewardedAd: rewarded!)
        adUnit = MediationRewardedAdUnit(configId: prebidConfigId, mediationDelegate: mediationDelegate!)
        
        if let isVideoProgressIndicatorVisible {
            adUnit?.isVideoProgressIndicatorVisible = isVideoProgressIndicatorVisible
        }
        
        if let storedAuctionResponse = storedAuctionResponse {
            Prebid.shared.storedAuctionResponse = storedAuctionResponse
        }
        
        adUnit?.fetchDemandBidInfo { [weak self] bidInfo in
            if self?.storedAuctionResponse != nil {
                Prebid.shared.storedAuctionResponse = nil
            }

            guard let self = self else { return }
            
            if bidInfo.resultCode != .prebidDemandFetchSuccess {
                self.fetchDemandFailedButton.isEnabled = true
            }
            
            self.rewarded?.load()
        }
    }
    
    // MARK: - Private Methods
    
    private func setupAdapterController() {
        adapterViewController?.bannerView.isHidden = true
        
        setupShowButton()
        setupActions()
        
        configIdLabel.isHidden = true
        adapterViewController?.actionsView.addArrangedSubview(configIdLabel)
    }
    
    private func setupShowButton() {
        adapterViewController?.showButton.isEnabled = false
        adapterViewController?.showButton.addTarget(self, action:#selector(self.showButtonClicked), for: .touchUpInside)
    }
    
    private func setupActions() {
        adapterViewController?.setupAction(fetchDemandFailedButton, "fetchDemandFailed called")
        adapterViewController?.setupAction(didLoadAdButton, "didLoadAd called")
        adapterViewController?.setupAction(didFailToLoadAdForAdUnitIdentifierButton, "didFailToLoadAdForAdUnitIdentifier called")
        adapterViewController?.setupAction(didFailToDisplayButton, "didFailToDisplay called")
        adapterViewController?.setupAction(didDisplayAdButton, "didDisplayAd called")
        adapterViewController?.setupAction(didHideAdButton, "didHideAd called")
        adapterViewController?.setupAction(didClickAdButton, "didClickAd called")
        adapterViewController?.setupAction(didRewardUserButton, "didRewardUser called")
    }
    
    private func resetEvents() {
        fetchDemandFailedButton.isEnabled = false
        didLoadAdButton.isEnabled = false
        didFailToLoadAdForAdUnitIdentifierButton.isEnabled = false
        didFailToDisplayButton.isEnabled = false
        didDisplayAdButton.isEnabled = false
        didHideAdButton.isEnabled = false
        didClickAdButton.isEnabled = false
        didRewardUserButton.isEnabled = false
    }
    
    @IBAction func showButtonClicked() {
        if let rewarded = rewarded, rewarded.isReady {
            adapterViewController?.showButton.isEnabled = false
            rewarded.show()
        }
    }

    private func registerSampleCustomRendererIfNeeded() {
        guard useSampleCustomRenderer, sampleCustomRenderer == nil else { return }

        let renderer = SampleRenderer()
        Prebid.register(renderer, as: .renderer)
        sampleCustomRenderer = renderer
    }
}

extension PrebidMAXRewardedController: MARewardedAdDelegate {
    func didLoad(_ ad: MAAd) {
        resetEvents()
        didLoadAdButton.isEnabled = true
        adapterViewController?.showButton.isEnabled = true
    }
    
    func didFailToLoadAd(forAdUnitIdentifier adUnitIdentifier: String, withError error: MAError) {
        Log.error(error.message)
        resetEvents()
        didFailToLoadAdForAdUnitIdentifierButton.isEnabled = true
    }
    
    func didFail(toDisplay ad: MAAd, withError error: MAError) {
        Log.error(error.message)
        resetEvents()
        didFailToDisplayButton.isEnabled = true
    }
    
    func didDisplay(_ ad: MAAd) {
        didDisplayAdButton.isEnabled = true
    }
    
    func didHide(_ ad: MAAd) {
        didHideAdButton.isEnabled = true
    }
    
    func didClick(_ ad: MAAd) {
        didClickAdButton.isEnabled = true
    }
    
    func didStartRewardedVideo(for ad: MAAd) {
        
    }
    
    func didCompleteRewardedVideo(for ad: MAAd) {
        
    }
    
    func didRewardUser(for ad: MAAd, with reward: MAReward) {
        didRewardUserButton.isEnabled = true
    }
}
