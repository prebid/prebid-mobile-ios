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

/// Base class for interstitial ads in Mediation API.
@objcMembers
public class MediationBaseInterstitialAdUnit : NSObject {
    
    /// Parameters for configuring banner ads.
    public var bannerParameters: BannerParameters {
        get { adUnitConfig.adConfiguration.bannerParameters }
    }
    
    /// Parameters for configuring video ads.
    public var videoParameters: VideoParameters {
        get { adUnitConfig.adConfiguration.videoParameters }
    }
    
    /// The position of the ad on the screen.
    public var adPosition: AdPosition {
        get { adUnitConfig.adPosition }
        set { adUnitConfig.adPosition = newValue }
    }
    
    /// Whether a video ad starts muted. Defaults to `false`.
    ///
    /// Read when each ad is loaded, so a change after loading applies to the next ad. Unmuting
    /// with the sound button on screen does not change this setting. A server-side `ismuted` in
    /// the bid response (`ext.prebid.passthrough[].adconfiguration`) overrides this value for that
    /// ad only. Has no effect on HTML ads.
    public var isMuted: Bool {
        get { adUnitConfig.adConfiguration.videoControlsConfig.isMuted }
        set { adUnitConfig.adConfiguration.videoControlsConfig.isMuted = newValue }
    }

    /// Indicates whether the sound button is visible in the video ad.
    public var isSoundButtonVisible: Bool {
        get { adUnitConfig.adConfiguration.videoControlsConfig.isSoundButtonVisible }
        set { adUnitConfig.adConfiguration.videoControlsConfig.isSoundButtonVisible = newValue }
    }

    /// Whether a video ad shows the remaining-time countdown. Defaults to `true` on `MediationRewardedAdUnit`
    /// and `false` on `MediationInterstitialAdUnit`.
    ///
    /// Read when each ad is loaded, so a change after loading applies to the next ad. A server-side
    /// `isvideoprogressindicatorvisible` in the bid response (`ext.prebid.passthrough[].adconfiguration`)
    /// overrides this value for that ad only. Has no effect on HTML ads.
    public var isVideoProgressIndicatorVisible: Bool {
        get { adUnitConfig.adConfiguration.isVideoProgressIndicatorVisible }
        set { adUnitConfig.adConfiguration.videoControlsConfig.isVideoProgressIndicatorVisibleOverride = newValue }
    }

    /// The area for the close button in the video ad.
    public var closeButtonArea: Double {
        get { adUnitConfig.adConfiguration.videoControlsConfig.closeButtonArea }
        set { adUnitConfig.adConfiguration.videoControlsConfig.closeButtonArea = newValue }
    }
    
    /// The position of the close button in the video ad.
    public var closeButtonPosition: Position {
        get { adUnitConfig.adConfiguration.videoControlsConfig.closeButtonPosition }
        set { adUnitConfig.adConfiguration.videoControlsConfig.closeButtonPosition = newValue }
    }
    
    /// The configuration ID for the ad unit.
    public var configId: String {
        adUnitConfig.configId
    }
    
    let adUnitConfig: AdUnitConfig
    
    var bidRequester: BidRequester?
    
    var completion: ((BidInfo) -> Void)?
    
    let mediationDelegate: PrebidMediationDelegate
    
    init(configId: String, mediationDelegate: PrebidMediationDelegate) {
        self.mediationDelegate = mediationDelegate
        adUnitConfig = AdUnitConfig(configId: configId)
        adUnitConfig.adConfiguration.isInterstitialAd = true
        adUnitConfig.adPosition = .fullScreen
        adUnitConfig.adFormats = [.banner, .video]
        adUnitConfig.adConfiguration.bannerParameters.api = PrebidConstants.supportedRenderingBannerAPISignals
        
        super.init()
        videoParameters.placement = .Interstitial
        videoParameters.plcmnt = .Interstitial
    }
    
    /// Makes bid request and setups mediation parameters.
    ///
    /// If another fetch for this ad unit is still in progress, `completion` is called at once with
    /// `.prebidSDKMisusePreviousFetchNotCompletedYet` and that fetch continues.
    /// - Parameters:
    ///   - completion: A closure called with the result code indicating the outcome of the demand fetch.
    public func fetchDemand(completion: ((ResultCode)->Void)?) {
        fetchDemand(connection: PrebidServerConnection.shared,
                    sdkConfiguration: Prebid.shared,
                    targeting: Targeting.shared,
                    completion: completion)
    }

    // See `AdUnit.fetchDemandBidInfo(adObject:completion:)` for why this is not a `fetchDemand` overload.

    /// Makes bid request and setups mediation parameters. Like `fetchDemand(completion:)`, but provides
    /// the full `BidInfo` (including the winning-bid economics) instead of only the result code.
    ///
    /// If another fetch for this ad unit is still in progress, `completion` is called at once with
    /// `.prebidSDKMisusePreviousFetchNotCompletedYet` and that fetch continues.
    /// - Parameters:
    ///   - completion: A closure called with a `BidInfo` object representing the fetched demand.
    public func fetchDemandBidInfo(completion: @escaping (_ bidInfo: BidInfo) -> Void) {
        fetchDemandBidInfo(
            connection: PrebidServerConnection.shared,
            sdkConfiguration: Prebid.shared,
            targeting: Targeting.shared,
            completion: completion
        )
    }

    // MARK: Arbitrary ORTB Configuration
    
    /// Sets the impression-level OpenRTB configuration string for the ad unit.
    ///
    /// - Parameter ortbConfig: The  impression-level OpenRTB configuration string to set. Can be `nil` to clear the configuration.
    public func setImpORTBConfig(_ ortbConfig: String?) {
        adUnitConfig.impORTBConfig = ortbConfig
    }
    
    /// Returns the impression-level OpenRTB configuration string.
    public func getImpORTBConfig() -> String? {
        adUnitConfig.impORTBConfig
    }
    
    /// Sets the global OpenRTB configuration string for the ad unit. It takes precedence over `Targeting.setGlobalOrtbConfig`.
    ///
    /// - Parameter ortbConfig: The global OpenRTB configuration string to set. Can be `nil` to clear the configuration.
    public func setGlobalORTBConfig(_ ortbConfig: String?) {
        adUnitConfig.globalORTBConfig = ortbConfig
    }
    
    /// Returns the global OpenRTB configuration string.
    public func getGlobalORTBConfig() -> String? {
        adUnitConfig.globalORTBConfig
    }
        
    // MARK: - Internal Methods
    
    // NOTE: do not use `private` to expose this method to unit tests
    func fetchDemand(
        connection: PrebidServerConnectionProtocol,
        sdkConfiguration: Prebid,
        targeting: Targeting,
        completion: ((ResultCode)->Void)?) {
        fetchDemandBidInfo(
            connection: connection,
            sdkConfiguration: sdkConfiguration,
            targeting: targeting,
            completion: completion.map {
                completion in { completion($0.resultCode) }
            })
    }

    // NOTE: do not use `private` to expose this method to unit tests
    func fetchDemandBidInfo(
        connection: PrebidServerConnectionProtocol,
        sdkConfiguration: Prebid,
        targeting: Targeting,
        completion: ((BidInfo) -> Void)?
    ) {
        guard bidRequester == nil else {
            // The running fetch keeps its own completion and is left alone.
            Log.warn("The previous fetch for this ad unit has not completed yet. This call completes with prebidSDKMisusePreviousFetchNotCompletedYet.")
            deliver(BidInfo(resultCode: .prebidSDKMisusePreviousFetchNotCompletedYet), to: completion)
            return
        }
        
        self.completion = completion
        
        mediationDelegate.cleanUpAdObject()
        
        bidRequester = Factory.createBidRequester(connection: connection,
                                                  sdkConfiguration: sdkConfiguration,
                                                  targeting: targeting,
                                                  adUnitConfiguration: adUnitConfig)
        
        bidRequester?.requestBids(completion: { [weak self] (bidResponse, error) in
            // The requester calls back on a background thread. `fetchDemandBidInfo` reads the fetch
            // state on the main thread, and the ad object belongs to the mediation SDK, so the
            // result is handled on the main thread, as in `MediationBannerAdUnit`.
            DispatchQueue.main.async {
                if let response = bidResponse {
                    self?.handleBidResponse(response)
                } else {
                    self?.handleBidRequestError(error)
                }
            }
        })
    }
    
    // MARK: - Private Methods
    
    private func handleBidResponse(_ bidResponse: BidResponse) {
        var demandResult = ResultCode.prebidDemandNoBids
        let targetingInfo = bidResponse.winningBid?.targetingInfo
        
        if let winningBid = bidResponse.winningBid, let targetingInfo {
            var adObjectSetupDictionary: [String: Any] = [
                PBMMediationConfigIdKey: configId,
                PBMMediationTargetingInfoKey: targetingInfo,
                PBMMediationAdUnitBidKey: winningBid
            ]
            
            if bidResponse.winningBid?.adFormat == .video {
                // Append video specific configurations
                let videoSetupDictionary: [String: Any] = [
                    PBMMediationVideoAdConfiguration: self.adUnitConfig.adConfiguration.videoControlsConfig,
                    PBMMediationVideoParameters: self.adUnitConfig.adConfiguration.videoParameters
                ]
                adObjectSetupDictionary.merge(videoSetupDictionary, uniquingKeysWith: { $1 })
            }
            
            if mediationDelegate.setUpAdObject(with: adObjectSetupDictionary) {
                demandResult = .prebidDemandFetchSuccess
            } else {
                demandResult = .prebidWrongArguments
            }   
        } else {
            Log.error("The winning bid is absent in response!")
        }

        // The interstitial attaches the winning bid's targeting only
        let bidInfo = BidInfo.create(
            resultCode: demandResult,
            bidResponse: bidResponse,
            attachedTargeting: targetingInfo
        )
        completeWithResult(bidInfo)
    }

    private func handleBidRequestError(_ error: Error?) {
        completeWithResult(BidInfo(resultCode: PBMError.demandResult(from: error)))
    }

    private func completeWithResult(_ bidInfo: BidInfo) {
        let completion = self.completion
        
        // Cleared first, so a fetch started from the completion is not taken for this one.
        markLoadingFinished()
        
        deliver(bidInfo, to: completion)
    }
    
    private func deliver(_ bidInfo: BidInfo, to completion: ((BidInfo) -> Void)?) {
        guard let completion else {
            return
        }
        
        DispatchQueue.main.async {
            completion(bidInfo)
        }
    }
    
    private func markLoadingFinished() {
        completion = nil
        bidRequester = nil
    }
}
