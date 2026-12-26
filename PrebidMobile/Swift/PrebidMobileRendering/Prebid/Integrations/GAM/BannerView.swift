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

fileprivate let assertionMessageMainThread = "Expected to only be called on the main thread"

/// The view that will display the particular banner ad. Built for rendering type of integration.
@objcMembers
public class BannerView:
    UIView,
    BannerEventInteractionDelegate,
    DisplayViewInteractionDelegate {
    
    /// The ad unit configuration.
    public let adUnitConfig: AdUnitConfig
    
    /// The event handler for banner view events.
    public let eventHandler: BannerEventHandler?
    
    // MARK: - Public Properties
    
    /// Banner-specific parameters.
    public var bannerParameters: BannerParameters {
        get { adUnitConfig.adConfiguration.bannerParameters }
    }
    
    /// Video-specific parameters.
    public var videoParameters: VideoParameters {
        get { adUnitConfig.adConfiguration.videoParameters }
    }
    
    /// The last bid response received.
    public var lastBidResponse: BidResponse? {
        adLoadFlowController?.bidResponse
    }
    
    /// ID of Stored Impression on the Prebid server
    public var configID: String {
        adUnitConfig.configId
    }
    
    /// The interval for refreshing the ad.
    public var refreshInterval: TimeInterval {
        get { adUnitConfig.refreshInterval }
        set { adUnitConfig.refreshInterval = newValue }
    }
    
    /// Additional sizes for the ad.
    public var additionalSizes: [CGSize]? {
        get { adUnitConfig.additionalSizes }
        set { adUnitConfig.additionalSizes = newValue }
    }
    
    /// The set of ad formats requested for this ad unit.
    ///
    /// Defaults to `[.banner]`. Set `[.video]` for an outstream video banner, or
    /// `[.banner, .video]` for a multiformat request.
    ///
    /// Only `.banner` and `.video` can be rendered by `BannerView`.
    public var adFormats: Set<AdFormat> {
        get { adUnitConfig.adFormats }
        set {
            guard let formats = AdFormat.validated(newValue, supported: Self.supportedAdFormats) else {
                return
            }
            
            adUnitConfig.adFormats = formats
        }
    }
    
    /// The ad format (e.g., banner, video).
    ///
    /// - Note: Deprecated. Use `adFormats` instead, which supports multiformat requests.
    ///   Assigning goes through `adFormats`, so unsupported values such as `.native`
    ///   are ignored with a warning.
    @available(*, deprecated, message: "Use `adFormats` instead.")
    public var adFormat: AdFormat {
        get { adUnitConfig.adFormats.first ?? .banner }
        set { adFormats = [newValue] }
    }
    
    /// The position of the ad on the screen.
    public var adPosition: AdPosition {
        get { adUnitConfig.adPosition }
        set { adUnitConfig.adPosition = newValue }
    }
    
    /// Whether an outstream video creative starts muted. Defaults to `false`.
    ///
    /// Read when each ad is loaded, so the value also applies to auto-refreshed ads. The user can
    /// still unmute the creative on screen; that does not change this setting. A server-side
    /// `ismuted` in the bid response (`ext.prebid.passthrough[].adconfiguration`) overrides this
    /// value for that ad only. Has no effect on HTML banners.
    public var isMuted: Bool {
        get { adUnitConfig.adConfiguration.videoControlsConfig.isMuted }
        set { adUnitConfig.adConfiguration.videoControlsConfig.isMuted = newValue }
    }
    
    /// Whether an outstream video creative shows a mute/unmute button. Defaults to `false`.
    ///
    /// Read when each video creative is created, so the value also applies to auto-refreshed
    /// ads. Has no effect on HTML banners.
    public var isSoundButtonVisible: Bool {
        get { adUnitConfig.adConfiguration.videoControlsConfig.isSoundButtonVisible }
        set { adUnitConfig.adConfiguration.videoControlsConfig.isSoundButtonVisible = newValue }
    }

    public weak var delegate: BannerViewDelegate?
    public weak var videoPlaybackDelegate: BannerViewVideoPlaybackDelegate?
    
    // MARK: Readonly storage
    
    var autoRefreshManager: AutoRefreshManager?
    var adLoadFlowController: AdLoadFlowController?
    
    // MARK: Externally observable
    
    var deployedView: UIView?
    var isRefreshStopped = false
    var isAdOpened = false
    
    // MARK: Computed helpers
    
    /// whether auto-refresh is allowed to occur now
    var mayRefreshNow: Bool {
        guard let controller = adLoadFlowController else {
            return false
        }
        
        if controller.hasFailedLoading {
            return  true
        }
        
        if isAdOpened || !isVisible() || isCreativeOpened || isVideoPlaying {
            return false
        }
        
        return  true
    }
    
    var isCreativeOpened : Bool {
        if let displayView = deployedView as? DisplayView {
            return displayView.isCreativeOpened
        }
        
        return false
    }
    
    /// Whether the deployed Prebid creative is a video that is currently playing.
    /// Read on every refresh tick so a video is never torn down mid-playback, while a
    /// creative that never reports playback (HTML, ad server, plugin) keeps refreshing.
    var isVideoPlaying: Bool {
        (deployedView as? DisplayView)?.isVideoPlaying ?? false
    }
    
    // MARK: - Public Methods
    
    /// Initializes a new `BannerView`.
    /// - Parameters:
    ///   - frame: The frame rectangle for the view.
    ///   - configID: The configuration ID for the ad unit.
    ///   - adSize: The size of the ad.
    ///   - eventHandler: The event handler for the banner view.
    public init(
        frame: CGRect,
        configID: String,
        adSize: CGSize,
        eventHandler: BannerEventHandler
    ) {
        adUnitConfig = AdUnitConfig(configId: configID, size: adSize)
        adUnitConfig.adConfiguration.bannerParameters.api = PrebidConstants.supportedRenderingBannerAPISignals

        self.eventHandler = eventHandler
        super.init(frame: frame)
        accessibilityLabel = PrebidConstants.ACCESSIBILITY_BANNER_VIEW
        
        let bannerAdLoader = BannerAdLoader(delegate: self)
        
        adLoadFlowController = AdLoadFlowController(
            bidRequesterFactory: { [adUnitConfig] config in
                Factory.createBidRequester(
                    connection: PrebidServerConnection.shared,
                    sdkConfiguration: Prebid.shared,
                    targeting: Targeting.shared,
                    adUnitConfiguration: adUnitConfig
                )
            },
            adLoader: bannerAdLoader,
            adUnitConfig: adUnitConfig,
            delegate: self,
            configValidationBlock: { adUnitConfig, renderWithPrebid in
                true
            })
        
        autoRefreshManager = AutoRefreshManager(
            prefetchTime: PrebidConstants.AD_PREFETCH_TIME,
            lockingQueue: adLoadFlowController?.dispatchQueue,
            lockProvider: { [weak self] in
                self?.adLoadFlowController?.mutationLock
            },
            refreshDelayBlock: { [weak self] in
                if let interval = self?.adUnitConfig.refreshInterval {
                    return NSNumber(value: interval)
                }
                return NSNumber(value: 60)
            },
            mayRefreshNowBlock: { [weak self] in
                self?.mayRefreshNow ?? false
            },
            refreshBlock: { [weak self] in
                // Checks `isRefreshStopped` on the ad load flow queue, so a tick that was
                // already in flight when `stopRefresh()` was called does not start a load.
                self?.adLoadFlowController?.enqueueNextStepAttempt()
            })
    }
    
    /// Convenience initializer for creating a `BannerView` with a configuration ID and event handler.
    /// - Parameters:
    ///   - configID: The configuration ID for the ad unit.
    ///   - eventHandler: The event handler for the banner view.
    public convenience init(
        configID: String,
        eventHandler: BannerEventHandler
    ) {
        let size = eventHandler.adSizes.first ?? CGSize()
        let frame = CGRect(origin: CGPoint.zero, size: size)
        
        self.init(
            frame: frame,
            configID: configID,
            adSize: size,
            eventHandler: eventHandler
        )
        
        if eventHandler.adSizes.count > 1 {
            self.additionalSizes = Array(eventHandler.adSizes.suffix(from: 1))
        }
    }
    
    /// Convenience initializer for creating a `BannerView` with a frame, configuration ID, and ad size.
    /// - Parameters:
    ///   - frame: The frame rectangle for the view.
    ///   - configID: The configuration ID for the ad unit.
    ///   - adSize: The size of the ad.
    public convenience init(
        frame: CGRect,
        configID: String,
        adSize: CGSize
    ) {
        self.init(
            frame: frame,
            configID: configID,
            adSize: adSize,
            eventHandler: BannerEventHandlerStandalone()
        )
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    /// Loads the ad for the banner view.
    public func loadAd() {
        guard let controller = adLoadFlowController else { return }

        // `loadAd()` turns auto-refresh back on after `stopRefresh()`. A load still under way
        // doesn't start another one, so the flag would otherwise stay set until the next bid
        // request. Clear it on the ad load flow queue, ahead of the refresh below.
        controller.enqueueGatedBlock { [weak self, weak controller] in
            guard let self, let controller, self.isRefreshStopped else { return }
            self.isRefreshStopped = false

            // Past `adLoadFlowControllerWillRequestPrimaryAd`, this load won't arm the timer.
            switch controller.flowState {
            case .primaryAdRequest, .loadingDisplayView, .readyToDeploy:
                self.autoRefreshManager?.setupRefreshTimer()
            case .idle, .bidRequest, .demandReceived, .loadingFailed:
                break
            }
        }
        controller.refresh()
    }
    
    /// Sets the stored auction response.
    ///
    /// This writes the SDK-wide `Prebid.shared.storedAuctionResponse`, so it applies to every ad unit
    /// and stays set after this banner is released. Set `Prebid.shared.storedAuctionResponse` to `nil`
    /// to stop using it.
    /// - Parameter storedAuction: The stored auction response string.
    public func setStoredAuctionResponse(storedAuction: String) {
        Prebid.shared.storedAuctionResponse = storedAuction
    }
    
    // MARK: Arbitrary ORTB Configuration
    
    /// Sets the impression-level OpenRTB configuration string for the ad unit.
    ///
    /// - Parameter ortbConfig: The  impression-level OpenRTB configuration string to set. Can be `nil` to clear the configuration.
    @objc public func setImpORTBConfig(_ ortbConfig: String?) {
        adUnitConfig.impORTBConfig = ortbConfig
    }
    
    /// Returns the impression-level OpenRTB configuration string.
    @objc public func getImpORTBConfig() -> String? {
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
    
    /// Stops the auto-refresh of the ad.
    ///
    /// A load that is already under way still finishes and still reports to the delegate.
    /// Call `loadAd()` to load again, which also turns auto-refresh back on.
    public func stopRefresh() {
        adLoadFlowController?.enqueueGatedBlock { [weak self] in
            self?.isRefreshStopped = true
            // A refresh scheduled for the ad on screen would otherwise still run,
            // and starting that load clears `isRefreshStopped` again.
            self?.autoRefreshManager?.cancelRefreshTimer()
        }
    }
    
    // MARK: Custom Renderer
    
    /// Subscribe to plugin renderer events
    public func setPluginEventDelegate(_ pluginEventDelegate: PluginEventDelegate) {
        PrebidMobilePluginRegister.shared.registerEventDelegate(
            pluginEventDelegate,
            adUnitConfigFingerprint: adUnitConfig.fingerprint
        )
    }
    
    // MARK: - DisplayViewInteractionDelegate
    
    public func trackImpression(forDisplayView: UIView) {
        guard let eventHandler = self.eventHandler,
              eventHandler.responds(to: #selector(BannerEventHandler.trackImpression)) else {
                  return
              }
        
        eventHandler.trackImpression()
        didDisplayAd()
    }
    
    public func viewControllerForModalPresentation(
        fromDisplayView: UIView
    ) -> UIViewController? {
        return viewControllerForPresentingModal
    }
    
    public func didLeaveApp(from displayView: UIView) {
        willLeaveApp()
    }
    
    public func willPresentModal(from displayView: UIView) {
        willPresentModal()
    }
    
    public func didDismissModal(from displayView: UIView) {
        didDismissModal()
    }
    
    // MARK: - BannerEventInteractionDelegate
    
    public func willPresentModal() {
        assert(Thread.isMainThread, assertionMessageMainThread)
        isAdOpened = true
        
        invokeDelegateSelector(#selector(BannerViewDelegate.bannerViewWillPresentModal))
    }
    
    public func didDismissModal() {
        assert(Thread.isMainThread, assertionMessageMainThread)
        isAdOpened = false
        
        invokeDelegateSelector(#selector(BannerViewDelegate.bannerViewDidDismissModal))
    }
    
    public func willLeaveApp() {
        assert(Thread.isMainThread, assertionMessageMainThread)
        
        invokeDelegateSelector(#selector(BannerViewDelegate.bannerViewWillLeaveApplication))
    }

    public func didDisplayAd() {
        assert(Thread.isMainThread, assertionMessageMainThread)
        
        invokeDelegateSelector(#selector(BannerViewDelegate.bannerViewDidDisplay))
    }

    public var viewControllerForPresentingModal: UIViewController? {
        guard let delegate = self.delegate,
              delegate.responds(to: #selector(BannerViewDelegate.bannerViewPresentationController)) else {
                  return nil
              }
        
        return delegate.bannerViewPresentationController()
    }
    
    // MARK: - Private Properties
    
    /// Formats that `BannerView` is able to render.
    private static let supportedAdFormats: [AdFormat] = [.banner, .video]
    
    // MARK: - Private Methods
    
    private func invokeDelegateSelector(_ selector: Selector) {
        guard let delegate = self.delegate,
              delegate.responds(to: selector) else {
                  return
              }
        
        delegate.perform(selector, with: self)
    }
    
    func deployView(_ view: UIView) {
        guard deployedView !== view else {
            return
        }
        
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            
            if let oldDeployedView = self.deployedView {
                self.insertSubview(view, aboveSubview: oldDeployedView)
                oldDeployedView.removeFromSuperview()
            } else {
                self.addSubview(view)
            }
            
            self.installDeployedViewConstraints(view: view)
            self.deployedView = view
            if let displayView = self.deployedView as? DisplayView {
                displayView.videoPlaybackDelegate = self
            }
            self.notifyRendererDidInjectView(view)
        }
    }
    
    private func reportLoadingSuccess(with size: CGSize) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self,
                  let delegate = self.delegate,
                  delegate.responds(to: #selector(BannerViewDelegate.bannerView(_:didReceiveAdWithAdSize:))) else {
                      return
                  }
            
            delegate.bannerView?(self, didReceiveAdWithAdSize: size)
        }
    }
    
    private func reportLoadingFailed(with error: Error?) {
        DispatchQueue.main.async { [weak  self] in
            guard let self = self else { return }
            
            self.deployedView?.removeFromSuperview()
            self.deployedView = nil
            
            if let delegate = self.delegate,
               delegate.responds(to: #selector(BannerViewDelegate.bannerView(_:didFailToReceiveAdWith:))) {
                delegate.bannerView?(self, didFailToReceiveAdWith: error ?? PBMError.error(description: "Unknown Error"))
            }
        }
    }
    
    private func reportAdExpired() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }

            // A non-refreshable banner keeps showing its creative; the app is only notified.
            guard self.adUnitConfig.refreshInterval > 0, !self.isRefreshStopped else {
                self.delegate?.bannerViewDidExpire?(self)
                return
            }

            self.autoRefreshManager?.cancelRefreshTimer()
            self.deployedView?.removeFromSuperview()
            self.deployedView = nil
            self.delegate?.bannerViewDidExpire?(self)
            self.adLoadFlowController?.refresh()
        }
    }
    
    private func installDeployedViewConstraints(view: UIView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        
        let widthConstraint = self.widthAnchor.constraint(equalTo: view.widthAnchor)
        let heightConstraint = self.heightAnchor.constraint(equalTo: view.heightAnchor)
        let centerX = view.centerXAnchor.constraint(equalTo: self.centerXAnchor)
        let centerY = view.centerYAnchor.constraint(equalTo: self.centerYAnchor)
        
        widthConstraint.priority = .defaultHigh
        heightConstraint.priority = .defaultHigh
        centerX.priority = .defaultHigh
        centerY.priority = .defaultHigh
        
        NSLayoutConstraint.activate([widthConstraint, heightConstraint, centerX, centerY])
    }
    
    // MARK: Renderer notification
    
    private func notifyRendererDidInjectView(_ injectedView: UIView) {
        guard let bid = lastBidResponse?.winningBid else {
            Log.debug("Failed to find last bid. Skipped final rendering phase.")
            return
        }
        
        // Notify plugin if it implements this method
        let plugin = PrebidMobilePluginRegister.shared.getPluginForPreferredRenderer(bid: bid)
        plugin.didInjectView?(injectedView, into: self)
    }
}

extension BannerView : AdLoadFlowControllerDelegate, BannerAdLoaderDelegate {
    // MARK: - AdLoadFlowControllerDelegate
    
    func adLoadFlowController(
        _ adLoadFlowController: AdLoadFlowController,
        failedWithError error: Error?
    ) {
        reportLoadingFailed(with: error)
    }
    
    func adLoadFlowControllerWillSendBidRequest(_ adLoadFlowController: AdLoadFlowController) {
        isRefreshStopped = false
        autoRefreshManager?.cancelRefreshTimer()
    }
    
    func adLoadFlowControllerWillRequestPrimaryAd(_ adLoadFlowController: AdLoadFlowController) {
        // `stopRefresh()` can land while the bid request is out. The load still finishes,
        // but it must not arm the next refresh.
        if !isRefreshStopped {
            autoRefreshManager?.setupRefreshTimer()
        }
        eventHandler?.interactionDelegate = self
    }
    
    /// Gates an auto-refresh tick only. A load already under way advances regardless, so
    /// stopping refresh mid-load cannot leave the banner blank and silent.
    func adLoadFlowControllerShouldContinue(_ adLoadFlowController: AdLoadFlowController) -> Bool {
        !isRefreshStopped
    }
    
    // MARK: - BannerAdLoaderDelegate
    
    func bannerAdLoader(
        _ bannerAdLoader: BannerAdLoader,
        loadedAdView adView: UIView,
        adSize: CGSize
    ) {
        deployView(adView)
        reportLoadingSuccess(with: adSize)
    }
    
    func bannerAdLoaderDidExpire(_ bannerAdLoader: BannerAdLoader) {
        reportAdExpired()
    }
}

extension BannerView: DisplayViewVideoPlaybackDelegate {
    
    func videoPlaybackDidPause() {
        videoPlaybackDelegate?.videoPlaybackDidPause(self)
    }
    
    func videoPlaybackDidResume() {
        videoPlaybackDelegate?.videoPlaybackDidResume(self)
    }
    
    func videoPlaybackWasMuted() {
        videoPlaybackDelegate?.videoPlaybackWasMuted(self)
    }
    
    func videoPlaybackWasUnmuted() {
        videoPlaybackDelegate?.videoPlaybackWasUnmuted(self)
    }
    
    func videoPlaybackDidComplete() {
        videoPlaybackDelegate?.videoPlaybackDidComplete(self)
    }
}
