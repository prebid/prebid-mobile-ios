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

/// This class is responsible for making bid request and providing the winning bid and targeting keywords to mediating SDKs.
/// This class is a part of Mediation API.
@objcMembers
public class MediationNativeAdUnit : NSObject {
    
    let mediationDelegate: PrebidMediationDelegate
    
    private let fetchLock = NSLock()
    private weak var requestInFlight: NativeRequest?
    
    // MARK: - Public Properties
    
    /// The native ad unit that makes native request.
    public var nativeAdUnit: NativeRequest
    
    var configID: String
    
    // MARK: - Public Methods
    
    /// Initializes a new instance of the `MediationNativeAdUnit` with the specified configuration ID and mediation delegate.
    /// - Parameters:
    ///   - configId: The configuration ID for the ad unit.
    ///   - mediationDelegate: The delegate for mediation-related tasks.
    public init(configId: String, mediationDelegate: PrebidMediationDelegate) {
        self.configID = configId
        self.mediationDelegate = mediationDelegate
        self.nativeAdUnit = NativeRequest(configId: configId)
    }
    
    /// Adds event trackers to the native ad unit.
    /// In-app native ads (`NativeAd`) support image trackers only, so request `EventTracking.Image` for them.
    /// See `NativeEventTracker`.
    /// - Parameter eventTrackers: An array of `NativeEventTracker` objects to add.
    public func addEventTracker(_ eventTrackers: [NativeEventTracker]) {
        nativeAdUnit.addNativeEventTracker(eventTrackers)
    }
    
    /// Adds native assets to the native ad unit.
    /// - Parameter assets: An array of `NativeAsset` objects to add.
    public func addNativeAssets(_ assets: [NativeAsset]) {
        nativeAdUnit.addNativeAssets(assets)
    }
    
    /// Sets the context type for the native ad unit.
    /// - Parameter contextType: The context type to set.
    public func setContextType(_ contextType: ContextType) {
        nativeAdUnit.context = contextType
    }
    
    /// Sets the placement type for the native ad unit.
    /// - Parameter placementType: The placement type to set.
    public func setPlacementType(_ placementType: PlacementType) {
        nativeAdUnit.placementType = placementType
    }
    
    /// Sets the placement count for the native ad unit.
    /// - Parameter placementCount: The placement count to set.
    public func setPlacementCount(_ placementCount: Int) {
        nativeAdUnit.placementCount = placementCount
    }
    
    /// Sets the context subtype for the native ad unit.
    /// - Parameter contextSubType: The context subtype to set.
    public func setContextSubType(_ contextSubType: ContextSubType) {
        nativeAdUnit.contextSubType = contextSubType
    }
    
    /// Sets the sequence for the native ad unit.
    /// - Parameter sequence: The sequence to set.
    public func setSequence(_ sequence: Int) {
        nativeAdUnit.sequence = sequence
    }
    
    /// Sets the asset URL support for the native ad unit.
    /// - Parameter assetURLSupport: The asset URL support value to set.
    public func setAssetURLSupport(_ assetURLSupport: Int) {
        nativeAdUnit.asseturlsupport = assetURLSupport
    }
    
    /// Sets the DURL support for the native ad unit.
    /// - Parameter dURLSupport: The DURL support value to set.
    public func setDURLSupport(_ dURLSupport: Int) {
        nativeAdUnit.durlsupport = dURLSupport
    }
    
    /// Sets the privacy value for the native ad unit.
    /// - Parameter privacy: The privacy value to set.
    public func setPrivacy(_ privacy: Int) {
        nativeAdUnit.privacy = privacy
    }
    
    /// Sets the extended data for the native ad unit.
    /// - Parameter ext: A dictionary containing the extended data to set.
    public func setExt(_ ext: [String: Any]) {
        nativeAdUnit.ext = ext
    }
    
    // MARK: Arbitrary ORTB Configuration
        
    /// Sets the impression-level OpenRTB configuration string for the ad unit.
    ///
    /// - Parameter ortbConfig: The  impression-level OpenRTB configuration string to set. Can be `nil` to clear the configuration.
    public func setImpORTBConfig(_ ortbConfig: String?) {
        nativeAdUnit.adUnitConfig.impORTBConfig = ortbConfig
    }
    
    /// Returns the impression-level OpenRTB configuration string.
    public func getImpORTBConfig() -> String? {
        nativeAdUnit.adUnitConfig.impORTBConfig
    }
    
    /// Sets the global OpenRTB configuration string for the ad unit. It takes precedence over `Targeting.setGlobalOrtbConfig`.
    ///
    /// - Parameter ortbConfig: The global OpenRTB configuration string to set. Can be `nil` to clear the configuration.
    public func setGlobalORTBConfig(_ ortbConfig: String?) {
        nativeAdUnit.adUnitConfig.globalORTBConfig = ortbConfig
    }
    
    /// Returns the global OpenRTB configuration string.
    public func getGlobalORTBConfig() -> String? {
        nativeAdUnit.adUnitConfig.globalORTBConfig
    }
    
    /// Makes bid request for the native ad unit and setups mediation parameters.
    ///
    /// Each mediation fetch delivers a single result and skips auto-refresh registration.
    /// While an earlier mediation request is still running, including after it reports a timeout,
    /// a new fetch completes with `.prebidSDKMisusePreviousFetchNotCompletedYet`.
    /// If a direct fetch or auto-refresh on `nativeAdUnit` already has a request in progress,
    /// the mediation fetch clears the ad object and can complete with `.prebidInternalSDKError`.
    /// - Parameter completion: The completion handler to call with the result code.
    public func fetchDemand(completion: ((ResultCode) -> Void)?) {
        baseFetchDemand(completion: completion.map { completion in { completion($0.resultCode) } })
    }
    
    /// Makes bid request for the native ad unit and setups mediation parameters. Like `fetchDemand(completion:)`,
    /// but provides the full `BidInfo` (including the winning-bid economics) instead of only the result code.
    ///
    /// Each mediation fetch delivers a single result and skips auto-refresh registration.
    /// While an earlier mediation request is still running, including after it reports a timeout,
    /// a new fetch completes with `.prebidSDKMisusePreviousFetchNotCompletedYet`.
    /// If a direct fetch or auto-refresh on `nativeAdUnit` already has a request in progress,
    /// the mediation fetch clears the ad object and can complete with `.prebidInternalSDKError`.
    /// - Parameter completion: A closure called with a `BidInfo` object representing the fetched demand.
    public func fetchDemandBidInfo(completion: @escaping (_ bidInfo: BidInfo) -> Void) {
        baseFetchDemand(completion: completion)
    }
    
    // MARK: - Private Methods
    
    private func baseFetchDemand(completion: ((BidInfo) -> Void)?) {
        let request = nativeAdUnit
        let started = fetchLock.withLock {
            guard requestInFlight == nil else { return false }
            requestInFlight = request
            return true
        }
        guard started else {
            Log.warn("\(String(describing: self)): the previous bid request is still in progress.")
            completeWithResult(BidInfo(resultCode: .prebidSDKMisusePreviousFetchNotCompletedYet), completion: completion)
            return
        }
        
        mediationDelegate.cleanUpAdObject()
        
        request.fetchDemandEvents(allowsAutoRefresh: false) { [weak self, weak request] event in
            guard let self, let request else { return }

            switch event {
            case .result(let bidInfo):
                // Hold the request until setup finishes so the in-flight slot stays occupied.
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    let result = self.setUpAdObject(with: bidInfo)
                    self.finish(request)
                    completion?(result)
                }
            case .timeout:
                self.completeWithResult(BidInfo(resultCode: .prebidDemandTimedOut), completion: completion)
            case .lateResponse:
                self.finish(request)
            }
        }
    }

    private func finish(_ request: NativeRequest) {
        fetchLock.withLock {
            if requestInFlight === request {
                requestInFlight = nil
            }
        }
    }

    private func setUpAdObject(with bidInfo: BidInfo) -> BidInfo {
        guard bidInfo.resultCode == .prebidDemandFetchSuccess else {
            return BidInfo.withoutAttachedBid(resultCode: bidInfo.resultCode, requestId: bidInfo.requestId)
        }
        
        // A response with bids but no designated winner reports success without caching a bid.
        let noBidInfo = BidInfo.withoutAttachedBid(resultCode: .prebidDemandNoBids, requestId: bidInfo.requestId)

        guard let targeting = bidInfo.targetingKeywords,
              let cacheId = targeting[PrebidLocalCacheIdKey],
              CacheManager.shared.isValid(cacheId: cacheId) else {
            Log.error("\(String(describing: self)): no local cache id in the targeting keywords.")
            return noBidInfo
        }

        guard let bidString = CacheManager.shared.get(cacheId: cacheId) else {
            Log.error("\(String(describing: self)): no bid for given cache id.")
            return noBidInfo
        }

        guard var fetchDemandInfo = Utils.shared.getDictionaryFromString(bidString) else {
            Log.error("\(String(describing: self)): parsing bid string to bid dictionary failed.")
            return noBidInfo
        }

        fetchDemandInfo[PrebidLocalCacheIdKey] = cacheId as AnyObject

        let adObjectSetupDictionary: [String: Any] = [
            PBMMediationConfigIdKey: configID,
            PBMMediationTargetingInfoKey: targeting,
            PBMMediationAdNativeResponseKey: fetchDemandInfo
        ]

        if mediationDelegate.setUpAdObject(with: adObjectSetupDictionary) {
            return bidInfo
        }
        return BidInfo.withoutAttachedBid(resultCode: .prebidWrongArguments, requestId: bidInfo.requestId)
    }
    
    private func completeWithResult(_ bidInfo: BidInfo, completion: ((BidInfo) -> Void)?) {
        guard let completion else {
            return
        }
        
        DispatchQueue.main.async {
            completion(bidInfo)
        }
    }
}
