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

import XCTest

@_spi(PBMInternal) @testable import PrebidMobile

// Returns a bid response whose winning bid references a named plugin renderer.
private class MockBannerViewWithCustomRenderer: BannerView {
    var mockRendererName: String = ""
    var mockRendererVersion: String = ""

    override var lastBidResponse: BidResponse? {
        let rawBid = RawSampleCustomRendererBidFabricator.makeSampleCustomRendererBid(
            rendererName: mockRendererName,
            rendererVersion: mockRendererVersion
        )
        let rawResponse = ORTBBidResponse<ORTBBidResponseExt, [String: Any], ORTBBidExt>(requestID: "")
        rawResponse.seatbid = [.init(bid: [rawBid])]
        return BidResponse(jsonDictionary: rawResponse.jsonDictionary)
    }
}

// Records the success and failure callbacks a banner delivers to the app.
private class RecordingBannerDelegate: NSObject, BannerViewDelegate {
    var onReceive: (() -> Void)?
    var failCount = 0

    func bannerViewPresentationController() -> UIViewController? { nil }

    func bannerView(_ bannerView: BannerView, didReceiveAdWithAdSize adSize: CGSize) {
        onReceive?()
    }

    func bannerView(_ bannerView: BannerView, didFailToReceiveAdWith error: Error) {
        failCount += 1
    }
}

// The primary ad server wins every request with the given creative.
private class AdServerWinningEventHandler: NSObject, BannerEventHandler {
    weak var loadingDelegate: BannerEventLoadingDelegate?
    weak var interactionDelegate: BannerEventInteractionDelegate?
    
    let adView: UIView
    var adSizes: [CGSize] { [adView.bounds.size] }
    
    init(adView: UIView) {
        self.adView = adView
    }
    
    func requestAd(with bidResponse: BidResponse?) {
        loadingDelegate?.adServerDidWin(adView, adSize: adView.bounds.size)
    }
    
    func trackImpression() {}
}

// Holds the primary ad request until the test lets the ad server win.
private class DeferredAdServerEventHandler: NSObject, BannerEventHandler {
    weak var loadingDelegate: BannerEventLoadingDelegate?
    weak var interactionDelegate: BannerEventInteractionDelegate?
    
    let adView: UIView
    var adSizes: [CGSize] { [adView.bounds.size] }
    var onRequest: (() -> Void)?
    
    init(adView: UIView) {
        self.adView = adView
    }
    
    func requestAd(with bidResponse: BidResponse?) {
        onRequest?()
    }
    
    /// Answers the request that is out with the ad server's own ad.
    func win() {
        loadingDelegate?.adServerDidWin(adView, adSize: adView.bounds.size)
    }
    
    func trackImpression() {}
}

// Returns a bid response whose winning bid is of the given format (banner or video).
private class MockBannerViewWithBidFormat: BannerView {
    var mockBidFormat = "banner"
    
    override var lastBidResponse: BidResponse? {
        let rawBid = RawWinningBidFabricator.makeRawWinningBid(price: 0.85, bidder: "some bidder", cacheID: "some-cache-id")
        rawBid.ext?.prebid?.type = mockBidFormat
        let rawResponse = ORTBBidResponse<ORTBBidResponseExt, [String: Any], ORTBBidExt>(requestID: "")
        rawResponse.seatbid = [.init(bid: [rawBid])]
        return BidResponse(jsonDictionary: rawResponse.jsonDictionary)
    }
}

class BannerViewTest: XCTestCase {
    override func tearDown() {
        Prebid.reset()
        
        super.tearDown()
    }
    
    func testConfigSetup() {
        let testID = "auid"
        
        let primarySize = CGSize(width: 320, height: 50)
        
        let bannerView = MockBannerView(frame: CGRect(origin: .zero, size: primarySize), configID: testID, adSize: primarySize, eventHandler: BannerEventHandlerStandalone())
        let adUnitConfig = bannerView.adUnitConfig
        
        XCTAssertEqual(adUnitConfig.configId, testID)
        XCTAssertEqual(adUnitConfig.adSize, primarySize)
        
        let moreSizes = [
            CGSize(width: 300, height: 250),
            CGSize(width: 728, height: 90),
        ]
        
        bannerView.additionalSizes = moreSizes
        
        XCTAssertEqual(adUnitConfig.additionalSizes?.count, moreSizes.count)
        for i in 0..<moreSizes.count {
            XCTAssertEqual(adUnitConfig.additionalSizes?[i], moreSizes[i])
        }
        
        let refreshInterval: TimeInterval = 40;
        
        bannerView.refreshInterval = refreshInterval
        XCTAssertEqual(adUnitConfig.refreshInterval, refreshInterval)
    }
    
    func testAdFormats() {
        let primarySize = CGSize(width: 300, height: 250)
        let bannerView = BannerView(frame: CGRect(origin: .zero, size: primarySize), configID: "auid", adSize: primarySize)
        let adUnitConfig = bannerView.adUnitConfig
        
        // Default: display banner only
        XCTAssertEqual(bannerView.adFormats, [.banner])
        XCTAssertEqual(adUnitConfig.adFormats, [.banner])
        XCTAssertEqual(adUnitConfig.adConfiguration.adFormats, [.banner])
        
        // Single format
        bannerView.adFormats = [.video]
        XCTAssertEqual(bannerView.adFormats, [.video])
        XCTAssertEqual(adUnitConfig.adFormats, [.video])
        XCTAssertEqual(adUnitConfig.adConfiguration.adFormats, [.video])
        
        // Multiformat
        bannerView.adFormats = [.banner, .video]
        XCTAssertEqual(bannerView.adFormats, [.banner, .video])
        XCTAssertEqual(adUnitConfig.adFormats, [.banner, .video])
        XCTAssertEqual(adUnitConfig.adConfiguration.adFormats, [.banner, .video])
    }
    
    @available(*, deprecated, message: "Covers the deprecated `adFormat` property.")
    func testDeprecatedAdFormatIsBackedByAdFormats() {
        let primarySize = CGSize(width: 300, height: 250)
        let bannerView = BannerView(frame: CGRect(origin: .zero, size: primarySize), configID: "auid", adSize: primarySize)
        
        XCTAssertEqual(bannerView.adFormat, .banner)
        
        // Legacy setter replaces the whole set
        bannerView.adFormat = .video
        XCTAssertEqual(bannerView.adFormat, .video)
        XCTAssertEqual(bannerView.adFormats, [.video])
        XCTAssertEqual(bannerView.adUnitConfig.adFormats, [.video])
        
        // New setter is visible through the legacy getter
        bannerView.adFormats = [.banner]
        XCTAssertEqual(bannerView.adFormat, .banner)
        
        // Legacy getter returns a member of a multiformat set
        bannerView.adFormats = [.banner, .video]
        XCTAssertTrue(bannerView.adFormats.contains(bannerView.adFormat))
    }
    
    func testAdFormatsRejectsEmptySet() {
        let primarySize = CGSize(width: 300, height: 250)
        let bannerView = BannerView(frame: CGRect(origin: .zero, size: primarySize), configID: "auid", adSize: primarySize)
        let adUnitConfig = bannerView.adUnitConfig
        
        bannerView.adFormats = [.banner, .video]
        
        bannerView.adFormats = []
        
        XCTAssertEqual(bannerView.adFormats, [.banner, .video], "Empty set must be ignored")
        XCTAssertEqual(adUnitConfig.adFormats, [.banner, .video])
        XCTAssertEqual(adUnitConfig.adConfiguration.adFormats, [.banner, .video])
    }
    
    func testAdFormatsRejectsUnsupportedFormats() {
        let primarySize = CGSize(width: 300, height: 250)
        let bannerView = BannerView(frame: CGRect(origin: .zero, size: primarySize), configID: "auid", adSize: primarySize)
        let adUnitConfig = bannerView.adUnitConfig
        
        // Unsupported only
        bannerView.adFormats = [.native]
        XCTAssertEqual(bannerView.adFormats, [.banner], "Native-only set must be ignored")
        XCTAssertEqual(adUnitConfig.adFormats, [.banner])
        XCTAssertEqual(adUnitConfig.adConfiguration.adFormats, [.banner])
        
        // Mixed supported + unsupported must be rejected as a whole
        bannerView.adFormats = [.banner, .video, .native]
        XCTAssertEqual(bannerView.adFormats, [.banner], "Set containing native must be ignored entirely")
        XCTAssertEqual(adUnitConfig.adFormats, [.banner])
        XCTAssertEqual(adUnitConfig.adConfiguration.adFormats, [.banner])
        
        // A valid set is still accepted afterwards
        bannerView.adFormats = [.banner, .video]
        XCTAssertEqual(bannerView.adFormats, [.banner, .video])
        XCTAssertEqual(adUnitConfig.adFormats, [.banner, .video])
        XCTAssertEqual(adUnitConfig.adConfiguration.adFormats, [.banner, .video])
    }
    
    @available(*, deprecated, message: "Covers the deprecated `adFormat` property.")
    func testDeprecatedAdFormatRejectsUnsupportedFormat() {
        let primarySize = CGSize(width: 300, height: 250)
        let bannerView = BannerView(frame: CGRect(origin: .zero, size: primarySize), configID: "auid", adSize: primarySize)
        
        bannerView.adFormat = .video
        bannerView.adFormat = .native
        
        XCTAssertEqual(bannerView.adFormat, .video, "Legacy setter must go through the same validation")
        XCTAssertEqual(bannerView.adFormats, [.video])
        XCTAssertEqual(bannerView.adUnitConfig.adFormats, [.video])
    }
    
    func testIsMutedIsBackedByVideoControlsConfig() {
        let bannerView = BannerView(frame: .zero, configID: "configID", adSize: CGSize(width: 300, height: 250))
        let videoControlsConfig = bannerView.adUnitConfig.adConfiguration.videoControlsConfig
        
        XCTAssertFalse(bannerView.isMuted, "Outstream video plays with sound unless the publisher asks otherwise")
        
        bannerView.isMuted = true
        XCTAssertTrue(bannerView.isMuted)
        XCTAssertTrue(videoControlsConfig.isMuted, "The value lives on the ad unit's video controls config, which each load copies")
        
        bannerView.isMuted = false
        XCTAssertFalse(videoControlsConfig.isMuted)
    }
    
    func testIsSoundButtonVisibleIsBackedByVideoControlsConfig() {
        let bannerView = BannerView(frame: .zero, configID: "configID", adSize: CGSize(width: 300, height: 250))
        let videoControlsConfig = bannerView.adUnitConfig.adConfiguration.videoControlsConfig
        
        XCTAssertFalse(bannerView.isSoundButtonVisible, "No mute button unless the publisher asks for one")
        
        bannerView.isSoundButtonVisible = true
        XCTAssertTrue(bannerView.isSoundButtonVisible)
        XCTAssertTrue(videoControlsConfig.isSoundButtonVisible)
        
        bannerView.isSoundButtonVisible = false
        XCTAssertFalse(videoControlsConfig.isSoundButtonVisible)
    }
    
    func testAccountErrorPropagation() {
        let testID = "auid"
        
        Prebid.shared.prebidServerAccountId = ""
        let primarySize = CGSize(width: 320, height: 50)
        
        let bannerView = MockBannerView(frame: CGRect(origin: .zero, size: primarySize), configID: testID, adSize: primarySize, eventHandler: BannerEventHandlerStandalone())
        let exp = expectation(description: "loading callback called")
        let delegate = TestBannerDelegate(exp: exp)
        bannerView.delegate = delegate
        
        bannerView.loadAd()
        
        waitForExpectations(timeout: 3)
    }
    
    func testVideoPlaybackDelegateEvents() throws {
        let testID = "auid"
        
        let primarySize = CGSize(width: 320, height: 50)
        let frame = CGRect(origin: .zero, size: primarySize)
        
        let bannerView = MockBannerView(frame: frame, configID: testID, adSize: primarySize, eventHandler: BannerEventHandlerStandalone())
        let delegate = TestBannerViewVideoPlaybackDelegate()
        bannerView.videoPlaybackDelegate = delegate
        
        let config = AdUnitConfig(configId: testID, size: primarySize)
        let bid = Bid(bid: ORTBBid(bidID: "", impid: "", price: 0.1))
        let displayView = DisplayView(frame: frame, bid: bid, adConfiguration: config)
        bannerView.deployView(displayView)
        
        // The dsiplay view delegate is set asynchronously, so we need to wait for that
        let predicate = NSPredicate { obj, _ in
            (obj as? DisplayView)?.videoPlaybackDelegate != nil
        }
        let delegateExpectation = expectation(for: predicate, evaluatedWith: displayView, handler: nil)
        wait(for: [delegateExpectation], timeout: 3.0)
        
        // Simulate video playback events
        displayView.videoAdDidPause()
        displayView.videoAdDidResume()
        displayView.videoAdWasMuted()
        displayView.videoAdWasUnmuted()
        
        XCTAssertTrue(delegate.events.contains(.pause))
        XCTAssertTrue(delegate.events.contains(.resume))
        XCTAssertTrue(delegate.events.contains(.mute))
        XCTAssertTrue(delegate.events.contains(.unmute))
        XCTAssertFalse(delegate.events.contains(.complete))
        
        displayView.videoAdDidFinish()
        XCTAssertTrue(delegate.events.contains(.complete))
    }

    // Regression: `AdUnitConfig` is shared across refreshes of a multiformat
    // banner, so `isBuiltInVideo` must be derived from the current bid on every
    // load rather than latched to `true` once a video creative has won. Each
    // load renders from its own copy; the ad unit's config is never written.
    func testIsBuiltInVideoTracksWinningBidFormatAcrossRefreshes() {
        let size = CGSize(width: 300, height: 250)
        let frame = CGRect(origin: .zero, size: size)
        let config = AdUnitConfig(configId: "configID", size: size)
        config.adFormats = [.banner, .video]
        
        XCTAssertFalse(config.adConfiguration.isBuiltInVideo)
        
        // Auction 1: video wins
        let videoView = DisplayView(frame: frame, bid: makeBid(type: "video"), adConfiguration: config)
        videoView.loadAd()
        XCTAssertEqual(videoView.renderedAdConfiguration?.winningBidAdFormat, .video)
        XCTAssertEqual(videoView.renderedAdConfiguration?.isBuiltInVideo, true)
        
        // Auction 2 (refresh, same config): HTML banner wins
        let bannerView = DisplayView(frame: frame, bid: makeBid(type: "banner"), adConfiguration: config)
        bannerView.loadAd()
        XCTAssertEqual(bannerView.renderedAdConfiguration?.winningBidAdFormat, .banner)
        XCTAssertEqual(bannerView.renderedAdConfiguration?.isBuiltInVideo, false,
                       "isBuiltInVideo must be false when a non-video creative wins on refresh")
        
        // Auction 3: video wins again
        let videoView2 = DisplayView(frame: frame, bid: makeBid(type: "video"), adConfiguration: config)
        videoView2.loadAd()
        XCTAssertEqual(videoView2.renderedAdConfiguration?.isBuiltInVideo, true)
        
        XCTAssertNil(config.adConfiguration.winningBidAdFormat, "Per-bid state stays off the ad unit's config")
        XCTAssertFalse(config.adConfiguration.isBuiltInVideo)
        XCTAssertNil(config.adConfiguration.rewardedConfig)
    }

    // The bid response can carry `ext.prebid.passthrough[].adconfiguration`, which the interstitial
    // path has always applied. Outstream video reads the same values, but only for the bid that
    // carries them: `AdUnitConfig` is shared across refreshes, so the server values go into the
    // `DisplayView`'s own copy and the ad unit keeps whatever the publisher set.
    func testServerSideVideoControlsApplyToTheirBidOnly() {
        let size = CGSize(width: 300, height: 250)
        let frame = CGRect(origin: .zero, size: size)
        let config = AdUnitConfig(configId: "configID", size: size)
        let publisherControls = config.adConfiguration.videoControlsConfig
        publisherControls.isMuted = true

        // Auction 1: the server asks for sound and a 15 s cap on this bid
        let soundOn = DisplayView(frame: frame, bid: makeBid(type: "video", serverIsMuted: false, serverMaxVideoDuration: 15), adConfiguration: config)
        soundOn.loadAd()
        XCTAssertEqual(soundOn.renderedVideoControls?.isMuted, false, "ismuted=0 wins over the app's setting for this bid")
        XCTAssertEqual(soundOn.renderedVideoControls?.maxVideoDuration, 15)
        XCTAssertTrue(publisherControls.isMuted, "The ad unit keeps the publisher's value")
        XCTAssertNil(publisherControls.maxVideoDuration, "Server values never land on the ad unit")

        // Auction 2 (refresh): no passthrough, so the publisher's value is back
        let noPassthrough = DisplayView(frame: frame, bid: makeBid(type: "video"), adConfiguration: config)
        noPassthrough.loadAd()
        XCTAssertEqual(noPassthrough.renderedVideoControls?.isMuted, true, "A bid without a passthrough renders with the app's setting")
        XCTAssertNil(noPassthrough.renderedVideoControls?.maxVideoDuration, "The previous bid's cap does not carry over")

        // Auction 3: the server asks for muted while the publisher has sound on
        publisherControls.isMuted = false
        let muted = DisplayView(frame: frame, bid: makeBid(type: "video", serverIsMuted: true), adConfiguration: config)
        muted.loadAd()
        XCTAssertEqual(muted.renderedVideoControls?.isMuted, true, "ismuted=1 mutes this bid")
        XCTAssertFalse(publisherControls.isMuted)

        // The copy still carries what the publisher set
        publisherControls.isSoundButtonVisible = true
        let withButton = DisplayView(frame: frame, bid: makeBid(type: "video", serverIsMuted: true), adConfiguration: config)
        withButton.loadAd()
        XCTAssertEqual(withButton.renderedVideoControls?.isSoundButtonVisible, true)
    }

    // The copy is only useful if the whole rendering pipeline is built from it: the transaction,
    // the creative and the ad view manager must all hold the copy, never the ad unit's config.
    func testRenderingPipelineIsBuiltFromThePerBidCopy() {
        // Exercise the real video pipeline with bundled media and no HTML companion, so
        // configuration propagation does not depend on WebKit process startup.
        let connection = PrebidServerConnection.shared
        let originalProtocolClasses = connection.protocolClasses
        connection.protocolClasses.append(MockServerURLProtocol.self)
        let mediaURL = "http://get_video/per-bid-copy.mp4"
        let rule = MockServerRule(urlNeedle: mediaURL,
                                  mimeType: MockServerMimeType.MP4.rawValue,
                                  connectionID: connection.internalID,
                                  fileName: "small.mp4")
        MockServer.shared.resetRules([rule])
        addTeardownBlock {
            connection.protocolClasses = originalProtocolClasses
            MockServer.shared.reset()
        }

        let size = CGSize(width: 300, height: 250)
        let config = AdUnitConfig(configId: "configID", size: size)
        config.adConfiguration.videoControlsConfig.isMuted = true

        // Inline VAST avoids a markup request; the only media request uses the rule above.
        let vast = """
        <VAST version="3.0">
          <Ad id="per-bid-copy">
            <InLine>
              <AdSystem>Prebid Test</AdSystem>
              <AdTitle>Configuration propagation</AdTitle>
              <Impression></Impression>
              <Creatives>
                <Creative>
                  <Linear>
                    <Duration>00:00:06</Duration>
                    <MediaFiles>
                      <MediaFile delivery="progressive" type="video/mp4" width="300" height="250">
                        \(mediaURL)
                      </MediaFile>
                    </MediaFiles>
                  </Linear>
                </Creative>
              </Creatives>
            </InLine>
          </Ad>
        </VAST>
        """
        let bid = makeBid(type: "video", serverIsMuted: false, adm: vast)
        let displayView = DisplayView(frame: CGRect(origin: .zero, size: size), bid: bid, adConfiguration: config)
        let loadingDelegate = RecordingDisplayViewLoadingDelegate()
        loadingDelegate.loaded = expectation(description: "displayViewDidLoadAd")
        displayView.loadingDelegate = loadingDelegate

        displayView.loadAd()
        waitForExpectations(timeout: Prebid.shared.creativeFactoryTimeoutPreRenderContent + 5)

        guard let rendered = displayView.renderedAdConfiguration, let manager = displayView.adViewManager as? AdViewManagerImpl else {
            return XCTFail("Expected the rendering copy and the ad view manager after a successful load")
        }
        XCTAssertFalse(rendered === config.adConfiguration, "Sanity: the copy is a different instance")
        XCTAssertTrue(manager.adConfiguration === rendered, "The ad view manager renders from the copy")
        XCTAssertTrue(manager.externalTransaction?.adConfiguration === rendered, "The transaction is built from the copy")
        XCTAssertTrue(manager.currentCreative is VideoCreative, "Sanity: the creative factory built the creative")
        XCTAssertTrue(manager.currentCreative?.creativeModel.adConfiguration === rendered, "The creative is built from the copy")
        XCTAssertEqual(manager.currentCreative?.creativeModel.adConfiguration?.videoControlsConfig.isMuted, false,
                       "The creative sees the server value")
        XCTAssertTrue(config.adConfiguration.videoControlsConfig.isMuted, "The ad unit keeps the publisher's value")
    }

    // MARK: - Stored auction response on release

    private func makeBanner() -> BannerView {
        let primarySize = CGSize(width: 320, height: 50)
        return BannerView(frame: CGRect(origin: .zero, size: primarySize), configID: "auid", adSize: primarySize)
    }

    // Releasing a banner must not clear the app-level stored auction response.
    func testReleasingBannerKeepsStoredAuctionResponseSetOnPrebid() {
        let storedAuctionResponse = "app-stored-auction-response"
        Prebid.shared.storedAuctionResponse = storedAuctionResponse

        weak var weakBanner: BannerView?
        autoreleasepool {
            let bannerView = makeBanner()
            weakBanner = bannerView
        }

        XCTAssertNil(weakBanner, "The banner must be deallocated for this test to be meaningful")
        XCTAssertEqual(Prebid.shared.storedAuctionResponse, storedAuctionResponse)
    }

    // The banner setter writes the SDK-wide value, which outlives the banner.
    func testStoredAuctionResponseSetByBannerOutlivesBanner() {
        let storedAuctionResponse = "banner-stored-auction-response"

        weak var weakBanner: BannerView?
        autoreleasepool {
            let bannerView = makeBanner()
            bannerView.setStoredAuctionResponse(storedAuction: storedAuctionResponse)
            weakBanner = bannerView
        }

        XCTAssertNil(weakBanner, "The banner must be deallocated for this test to be meaningful")
        XCTAssertEqual(Prebid.shared.storedAuctionResponse, storedAuctionResponse)
    }

    // MARK: - Auto-refresh vs. video creatives
    
    // Regression: the primary ad server can win over a Prebid video bid (no matching line item,
    // app event timeout). `lastBidResponse` still holds the losing video bid, so the timer must
    // not be cancelled based on it - the GAM creative on screen must keep refreshing.
    func testAdServerWinOverVideoBidKeepsAutoRefresh() {
        let bannerView = makeBannerView(bidFormat: "video")
        let window = makeVisible(bannerView)
        defer { window.isHidden = true }
        armRefreshTimer(bannerView)
        
        let adServerCreative = UIView(frame: bannerView.bounds)
        bannerView.bannerAdLoader(BannerAdLoader(delegate: bannerView), loadedAdView: adServerCreative, adSize: bannerView.bounds.size)
        
        XCTAssertNotNil(bannerView.autoRefreshManager?.delayedBlock, "Loading an ad must never cancel the refresh timer")
        waitForDeploy(of: adServerCreative, in: bannerView)
        XCTAssertFalse(bannerView.isVideoPlaying)
        XCTAssertTrue(bannerView.mayRefreshNow, "The ad server creative on screen must keep refreshing")
    }
    
    func testBannerWinningBidKeepsAutoRefresh() {
        let bannerView = makeBannerView(bidFormat: "banner")
        armRefreshTimer(bannerView)
        
        bannerView.bannerAdLoader(BannerAdLoader(delegate: bannerView), loadedAdView: UIView(frame: bannerView.bounds), adSize: bannerView.bounds.size)
        
        XCTAssertNotNil(bannerView.autoRefreshManager?.delayedBlock, "An HTML banner keeps the configured auto-refresh")
    }
    
    // A refresh is already scheduled while an ad is on screen. If `stopRefresh()` leaves it in
    // place, the tick runs, the new load clears `isRefreshStopped` and refreshing never stops.
    func testStopRefreshCancelsTheScheduledRefresh() {
        let bannerView = makeBannerView(bidFormat: "banner")
        armRefreshTimer(bannerView)
        
        bannerView.stopRefresh()
        
        // `stopRefresh()` is applied on the ad load flow queue
        let applied = expectation(description: "stopRefresh applied")
        bannerView.adLoadFlowController?.enqueueGatedBlock { applied.fulfill() }
        wait(for: [applied], timeout: 1)
        
        XCTAssertTrue(bannerView.isRefreshStopped)
        XCTAssertNil(bannerView.autoRefreshManager?.delayedBlock, "A stopped banner must not keep a scheduled refresh")
    }
    
    // A tick can already be in flight when `stopRefresh()` is called: the timer has run on the
    // ad load flow queue and holds `mutationLock`, and its main-queue callback is still pending.
    // The refresh that callback enqueues lands behind the stop and must not start a load.
    func testStopRefreshWinsOverRefreshTickInFlight() {
        let bannerView = makeBannerView(bidFormat: "banner")
        guard let controller = bannerView.adLoadFlowController else {
            return XCTFail("BannerView must own an AdLoadFlowController")
        }
        
        // The timer takes the lock before it hops to the main queue
        controller.mutationLock.lock()
        bannerView.stopRefresh()
        // The tick's main-queue callback
        bannerView.autoRefreshManager?.refreshBlock()
        controller.mutationLock.unlock()
        
        let drained = expectation(description: "ad load flow queue drained")
        controller.enqueueGatedBlock { drained.fulfill() }
        wait(for: [drained], timeout: 1)
        
        XCTAssertTrue(bannerView.isRefreshStopped, "The tick must not clear the stop")
        XCTAssertEqual(controller.flowState, .idle, "A stopped banner must not start a new load")
    }
    
    // Stopping auto-refresh must not strand a load that is already in flight, and must not let
    // that load arm the next refresh. The real sequence: `loadAd()`, then `stopRefresh()` while
    // the bid request is out, then the bid response and the ad server's ad. The ad must still
    // deploy and the app must still get its callback; otherwise the banner stays blank with no
    // `didReceiveAd` and no `didFailToReceiveAd`. Requesting the primary ad arms the refresh
    // timer, which a stopped banner must skip: its ticks would be refused, but while the banner
    // is hidden the timer re-arms itself every interval.
    func testStopRefreshDuringALoadStillDeploysTheAd() throws {
        let adSize = CGSize(width: 320, height: 50)
        let adView = UIView(frame: CGRect(origin: .zero, size: adSize))
        let bannerView = BannerView(frame: CGRect(origin: .zero, size: adSize),
                                    configID: "configID",
                                    adSize: adSize,
                                    eventHandler: AdServerWinningEventHandler(adView: adView))
        let delegate = RecordingBannerDelegate()
        bannerView.delegate = delegate
        
        // Holds the bid response until the test releases it
        let bidRequester = MockDeferredBidRequester()
        let controller = AdLoadFlowController(bidRequesterFactory: { _ in bidRequester },
                                              adLoader: BannerAdLoader(delegate: bannerView),
                                              adUnitConfig: bannerView.adUnitConfig,
                                              delegate: bannerView,
                                              configValidationBlock: { _, _ in true })
        bannerView.adLoadFlowController = controller
        defer { bannerView.autoRefreshManager?.cancelRefreshTimer() }
        
        bannerView.loadAd()
        drainFlowQueue(of: controller)
        XCTAssertTrue(bidRequester.hasPendingRequest, "Sanity: the bid request is out")
        
        // The app stops auto-refresh while the bid request is in flight
        bannerView.stopRefresh()
        drainFlowQueue(of: controller)
        
        // The bids come back and the ad server returns its own ad
        let received = expectation(description: "didReceiveAd")
        delegate.onReceive = { received.fulfill() }
        let bidResponse = try BidResponseTransformer.transform(BidResponseTransformer.someValidResponse)
        bidRequester.respond(with: bidResponse, error: nil)
        wait(for: [received], timeout: 2)
        waitForDeploy(of: adView, in: bannerView)
        
        XCTAssertEqual(delegate.failCount, 0, "A stopped banner must not report a failure for an ad it received")
        XCTAssertTrue(bannerView.isRefreshStopped, "Finishing the load must not restart auto-refresh")
        XCTAssertNil(bannerView.autoRefreshManager?.delayedBlock, "A stopped banner must not arm another refresh")
    }
    
    // `loadAd()` turns auto-refresh back on after `stopRefresh()`, also when it is called while
    // the load that was under way at the stop is still waiting for its bids (for example, the
    // view reappears before the first load finishes). That load requests the primary ad after
    // the new `loadAd()`, so it must arm the refresh timer.
    func testLoadAdAfterStopRefreshDuringABidRequestTurnsRefreshBackOn() throws {
        let adSize = CGSize(width: 320, height: 50)
        let adView = UIView(frame: CGRect(origin: .zero, size: adSize))
        let bannerView = BannerView(frame: CGRect(origin: .zero, size: adSize),
                                    configID: "configID",
                                    adSize: adSize,
                                    eventHandler: AdServerWinningEventHandler(adView: adView))
        let delegate = RecordingBannerDelegate()
        bannerView.delegate = delegate
        
        let bidRequester = MockDeferredBidRequester()
        let controller = AdLoadFlowController(bidRequesterFactory: { _ in bidRequester },
                                              adLoader: BannerAdLoader(delegate: bannerView),
                                              adUnitConfig: bannerView.adUnitConfig,
                                              delegate: bannerView,
                                              configValidationBlock: { _, _ in true })
        bannerView.adLoadFlowController = controller
        defer { bannerView.autoRefreshManager?.cancelRefreshTimer() }
        
        bannerView.loadAd()
        drainFlowQueue(of: controller)
        XCTAssertTrue(bidRequester.hasPendingRequest, "Sanity: the bid request is out")
        
        bannerView.stopRefresh()
        bannerView.loadAd()
        drainFlowQueue(of: controller)
        XCTAssertFalse(bannerView.isRefreshStopped, "loadAd() must turn auto-refresh back on")
        XCTAssertEqual(controller.flowState, .bidRequest, "The load under way must not start another one")
        
        let received = expectation(description: "didReceiveAd")
        delegate.onReceive = { received.fulfill() }
        let bidResponse = try BidResponseTransformer.transform(BidResponseTransformer.someValidResponse)
        bidRequester.respond(with: bidResponse, error: nil)
        wait(for: [received], timeout: 2)
        waitForDeploy(of: adView, in: bannerView)
        
        XCTAssertEqual(delegate.failCount, 0)
        XCTAssertFalse(bannerView.isRefreshStopped)
        XCTAssertNotNil(bannerView.autoRefreshManager?.delayedBlock, "The load must arm the next refresh")
    }
    
    // Same, when the load under way has already requested the primary ad: the callback that arms
    // the timer has run, skipped by the stop, and won't run again for this load. `loadAd()` must
    // arm the timer itself.
    func testLoadAdAfterStopRefreshDuringAPrimaryAdRequestTurnsRefreshBackOn() throws {
        let adSize = CGSize(width: 320, height: 50)
        let adView = UIView(frame: CGRect(origin: .zero, size: adSize))
        let eventHandler = DeferredAdServerEventHandler(adView: adView)
        let bannerView = BannerView(frame: CGRect(origin: .zero, size: adSize),
                                    configID: "configID",
                                    adSize: adSize,
                                    eventHandler: eventHandler)
        let delegate = RecordingBannerDelegate()
        bannerView.delegate = delegate
        
        let bidRequester = MockDeferredBidRequester()
        let controller = AdLoadFlowController(bidRequesterFactory: { _ in bidRequester },
                                              adLoader: BannerAdLoader(delegate: bannerView),
                                              adUnitConfig: bannerView.adUnitConfig,
                                              delegate: bannerView,
                                              configValidationBlock: { _, _ in true })
        bannerView.adLoadFlowController = controller
        defer { bannerView.autoRefreshManager?.cancelRefreshTimer() }
        
        bannerView.loadAd()
        drainFlowQueue(of: controller)
        
        let requested = expectation(description: "primary ad requested")
        eventHandler.onRequest = { requested.fulfill() }
        let bidResponse = try BidResponseTransformer.transform(BidResponseTransformer.someValidResponse)
        bidRequester.respond(with: bidResponse, error: nil)
        wait(for: [requested], timeout: 2)
        XCTAssertEqual(controller.flowState, .primaryAdRequest, "Sanity: the primary ad request is out")
        
        bannerView.stopRefresh()
        drainFlowQueue(of: controller)
        XCTAssertNil(bannerView.autoRefreshManager?.delayedBlock, "Sanity: the stop cancels the timer")
        
        bannerView.loadAd()
        drainFlowQueue(of: controller)
        XCTAssertFalse(bannerView.isRefreshStopped, "loadAd() must turn auto-refresh back on")
        XCTAssertNotNil(bannerView.autoRefreshManager?.delayedBlock, "loadAd() must arm the refresh this load skipped")
        
        let received = expectation(description: "didReceiveAd")
        delegate.onReceive = { received.fulfill() }
        eventHandler.win()
        wait(for: [received], timeout: 2)
        waitForDeploy(of: adView, in: bannerView)
        
        XCTAssertEqual(delegate.failCount, 0)
        XCTAssertNotNil(bannerView.autoRefreshManager?.delayedBlock, "Deploying the ad must keep the refresh armed")
    }
    
    // The gate is driven by the creative's own playback callbacks, evaluated on every tick,
    // so it self-recovers once playback ends and protects a replay ("watch again") too.
    func testRefreshIsSkippedWhileVideoIsPlaying() {
        let bannerView = makeBannerView(bidFormat: "video")
        let window = makeVisible(bannerView)
        defer { window.isHidden = true }
        
        let videoCreative = DisplayView(frame: bannerView.bounds, bid: makeBid(type: "video"), adConfiguration: bannerView.adUnitConfig)
        bannerView.deployView(videoCreative)
        waitForDeploy(of: videoCreative, in: bannerView)
        XCTAssertTrue(bannerView.mayRefreshNow, "Sanity: nothing is playing yet")
        
        videoCreative.videoAdDidStart()
        XCTAssertTrue(bannerView.isVideoPlaying)
        XCTAssertFalse(bannerView.mayRefreshNow, "A video creative in flight must not be torn down by auto-refresh")
        
        videoCreative.videoAdDidFinish()
        XCTAssertFalse(bannerView.isVideoPlaying)
        XCTAssertTrue(bannerView.mayRefreshNow, "Once the video has finished the next tick must proceed")
        
        // Watch again
        videoCreative.videoAdDidStart()
        XCTAssertFalse(bannerView.mayRefreshNow, "A replay is protected like the first playback")
    }
    
    // HTML creatives and plugin-rendered views never report playback, so they keep refreshing.
    func testCreativeWithoutPlaybackEventsDoesNotBlockRefresh() {
        let bannerView = makeBannerView(bidFormat: "video")
        let window = makeVisible(bannerView)
        defer { window.isHidden = true }
        
        let pluginCreative = MockDisplayView(frame: bannerView.bounds)
        bannerView.deployView(pluginCreative)
        waitForDeploy(of: pluginCreative, in: bannerView)
        
        XCTAssertFalse(bannerView.isVideoPlaying)
        XCTAssertTrue(bannerView.mayRefreshNow)
    }
    
    private func makeVisible(_ bannerView: BannerView) -> UIWindow {
        let window = UIWindow(frame: CGRect(origin: .zero, size: CGSize(width: 320, height: 480)))
        window.addSubview(bannerView)
        window.isHidden = false
        return window
    }
    
    // Returns once everything already queued on the ad load flow queue has run.
    private func drainFlowQueue(of controller: AdLoadFlowController) {
        let drained = expectation(description: "ad load flow queue drained")
        controller.enqueueGatedBlock { drained.fulfill() }
        wait(for: [drained], timeout: 1)
    }
    
    // `deployView` installs the view on the main queue asynchronously.
    private func waitForDeploy(of view: UIView, in bannerView: BannerView) {
        let predicate = NSPredicate { obj, _ in
            (obj as? BannerView)?.deployedView === view
        }
        wait(for: [expectation(for: predicate, evaluatedWith: bannerView, handler: nil)], timeout: 3.0)
    }
    
    private func makeBannerView(bidFormat: String) -> MockBannerViewWithBidFormat {
        let size = CGSize(width: 300, height: 250)
        let bannerView = MockBannerViewWithBidFormat(frame: CGRect(origin: .zero, size: size),
                                                     configID: "configID",
                                                     adSize: size,
                                                     eventHandler: BannerEventHandlerStandalone())
        bannerView.mockBidFormat = bidFormat
        return bannerView
    }
    
    private func armRefreshTimer(_ bannerView: BannerView) {
        guard let controller = bannerView.adLoadFlowController else {
            return XCTFail("BannerView must own an AdLoadFlowController")
        }
        bannerView.adLoadFlowControllerWillRequestPrimaryAd(controller)
        XCTAssertNotNil(bannerView.autoRefreshManager?.delayedBlock, "Sanity: the timer is armed when the primary ad is requested")
    }
    
    private func makeBid(type: String, serverIsMuted: Bool? = nil, serverMaxVideoDuration: Int? = nil, adm: String? = nil) -> Bid {
        let rawBid = ORTBBid<ORTBBidExt>(bidID: "", impid: "", price: 0.1)
        rawBid.adm = adm
        rawBid.ext = .init()
        rawBid.ext?.prebid = .init()
        rawBid.ext?.prebid?.type = type
        if serverIsMuted != nil || serverMaxVideoDuration != nil {
            let adConfiguration = ORTBAdConfiguration()
            adConfiguration.isMuted = serverIsMuted.map { NSNumber(value: $0) }
            adConfiguration.maxVideoDuration = serverMaxVideoDuration.map { NSNumber(value: $0) }
            let passthrough = ORTBExtPrebidPassthrough()
            passthrough.type = "prebidmobilesdk"
            passthrough.adConfiguration = adConfiguration
            rawBid.ext?.prebid?.passthrough = [passthrough]
        }
        return Bid(bid: rawBid)
    }
    
    func testBannerViewReportsExpirationAndKeepsDeployedViewWhenRefreshStopped() {
        let bannerView = MockBannerView(
            frame: CGRect(origin: .zero, size: CGSize(width: 320, height: 50)),
            configID: "auid",
            adSize: CGSize(width: 320, height: 50),
            eventHandler: BannerEventHandlerStandalone()
        )
        bannerView.isRefreshStopped = true

        assertExpirationKeepsDeployedView(of: bannerView)
    }

    func testBannerViewReportsExpirationAndKeepsDeployedViewWhenRefreshIsDisabled() {
        let bannerView = MockBannerView(
            frame: CGRect(origin: .zero, size: CGSize(width: 320, height: 50)),
            configID: "auid",
            adSize: CGSize(width: 320, height: 50),
            eventHandler: BannerEventHandlerStandalone()
        )
        // Refresh is disabled by a negative interval: the setter clamps anything
        // non-negative up to `refreshIntervalMin`, so assigning 0 would yield 15.
        bannerView.refreshInterval = -1
        XCTAssertEqual(bannerView.refreshInterval, 0)

        assertExpirationKeepsDeployedView(of: bannerView)
    }

    private func assertExpirationKeepsDeployedView(
        of bannerView: MockBannerView,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let adLoadFlowController = TestAdLoadFlowController(adUnitConfig: bannerView.adUnitConfig)
        bannerView.adLoadFlowController = adLoadFlowController
        let autoRefreshManager = AutoRefreshManager(
            prefetchTime: PrebidConstants.AD_PREFETCH_TIME,
            lockingQueue: nil,
            lockProvider: nil,
            refreshDelayBlock: { 30 },
            mayRefreshNowBlock: { true },
            refreshBlock: {}
        )
        autoRefreshManager.setupRefreshTimer()
        XCTAssertNotNil(autoRefreshManager.delayedBlock, file: file, line: line)
        bannerView.autoRefreshManager = autoRefreshManager
        let deployedView = UIView()
        bannerView.deployView(deployedView)
        let expirationExpectation = expectation(description: "Banner expiration callback")
        let delegate = TestBannerDelegate(expireExp: expirationExpectation)
        delegate.onExpire = { bannerView in
            XCTAssertTrue(bannerView.deployedView === deployedView, file: file, line: line)
        }
        bannerView.delegate = delegate

        let adLoader = BannerAdLoader(delegate: bannerView)
        bannerView.bannerAdLoaderDidExpire(adLoader)

        waitForExpectations(timeout: 1.0)
        XCTAssertTrue(bannerView.deployedView === deployedView, file: file, line: line)
        XCTAssertTrue(deployedView.superview === bannerView, file: file, line: line)
        XCTAssertNotNil(autoRefreshManager.delayedBlock, file: file, line: line)
        XCTAssertEqual(adLoadFlowController.refreshCallCount, 0, file: file, line: line)
        XCTAssertEqual(delegate.failCallCount, 0, file: file, line: line)

        autoRefreshManager.cancelRefreshTimer()
    }
    
    func testBannerViewReportsExpirationAndRemovesDeployedViewWithoutFailureWhenRefreshIsConfigured() {
        let bannerView = MockBannerView(
            frame: CGRect(origin: .zero, size: CGSize(width: 320, height: 50)),
            configID: "auid",
            adSize: CGSize(width: 320, height: 50),
            eventHandler: BannerEventHandlerStandalone()
        )
        bannerView.refreshInterval = 30
        let adLoadFlowController = TestAdLoadFlowController(adUnitConfig: bannerView.adUnitConfig)
        let autoRefreshManager = AutoRefreshManager(
            prefetchTime: PrebidConstants.AD_PREFETCH_TIME,
            lockingQueue: nil,
            lockProvider: nil,
            refreshDelayBlock: { 30 },
            mayRefreshNowBlock: { true },
            refreshBlock: {}
        )
        autoRefreshManager.setupRefreshTimer()
        XCTAssertNotNil(autoRefreshManager.delayedBlock)
        bannerView.autoRefreshManager = autoRefreshManager
        let refreshExpectation = expectation(description: "Banner expiration refreshes ad load flow")
        adLoadFlowController.refreshHandler = {
            XCTAssertNil(autoRefreshManager.delayedBlock)
            refreshExpectation.fulfill()
        }
        bannerView.adLoadFlowController = adLoadFlowController
        let expirationExpectation = expectation(description: "Banner expiration callback")
        let delegate = TestBannerDelegate(expireExp: expirationExpectation)
        delegate.onExpire = { bannerView in
            XCTAssertNil(bannerView.deployedView)
            XCTAssertNil(autoRefreshManager.delayedBlock)
        }
        bannerView.delegate = delegate
        let deployedView = UIView()
        bannerView.deployView(deployedView)
        
        let adLoader = BannerAdLoader(delegate: bannerView)
        bannerView.bannerAdLoaderDidExpire(adLoader)
        
        waitForExpectations(timeout: 1.0)
        XCTAssertNil(bannerView.deployedView)
        XCTAssertEqual(delegate.failCallCount, 0)
        XCTAssertEqual(adLoadFlowController.refreshCallCount, 1)
    }
    
}

class BannerViewDidInjectViewTests: XCTestCase {

    private let pluginName = "SampleRenderer"
    private let pluginVersion = "1.0.0"
    private let adSize = CGSize(width: 320, height: 50)

    override func setUp() {
        super.setUp()
        PrebidMobilePluginRegister.shared.unregisterAllPlugins()
    }

    override func tearDown() {
        PrebidMobilePluginRegister.shared.unregisterAllPlugins()
        Prebid.reset()
        super.tearDown()
    }

    // MARK: - Happy path

    func testDidInjectViewIsCalledOnMatchingPlugin() {
        let renderer = makeMockRenderer()
        PrebidMobilePluginRegister.shared.registerPlugin(renderer)

        let bannerView = makeRendererBannerView()
        bannerView.deployView(UIView())

        flushMainQueue()

        XCTAssertEqual(renderer.didInjectViewCallCount, 1)
    }

    func testDidInjectViewReceivesCorrectViewAndBannerView() {
        let renderer = makeMockRenderer()
        PrebidMobilePluginRegister.shared.registerPlugin(renderer)

        let bannerView = makeRendererBannerView()
        let injectedView = UIView()
        bannerView.deployView(injectedView)

        flushMainQueue()

        XCTAssertIdentical(renderer.capturedInjectedView, injectedView)
        XCTAssertIdentical(renderer.capturedBannerView, bannerView)
    }

    func testDidInjectViewCalledAgainOnSubsequentDeploy() {
        let renderer = makeMockRenderer()
        PrebidMobilePluginRegister.shared.registerPlugin(renderer)

        let bannerView = makeRendererBannerView()
        bannerView.deployView(UIView())
        flushMainQueue()
        bannerView.deployView(UIView())
        flushMainQueue()

        XCTAssertEqual(renderer.didInjectViewCallCount, 2)
    }

    // MARK: - No-op cases

    func testDidInjectViewNotCalledWhenBidResponseIsNil() {
        let renderer = makeMockRenderer()
        PrebidMobilePluginRegister.shared.registerPlugin(renderer)

        // Plain BannerView — lastBidResponse is nil because no ad has loaded.
        let bannerView = BannerView(
            frame: CGRect(origin: .zero, size: adSize),
            configID: "test-id",
            adSize: adSize
        )
        bannerView.deployView(UIView())

        flushMainQueue()

        XCTAssertEqual(renderer.didInjectViewCallCount, 0)
    }

    // MARK: - Helpers

    private func makeMockRenderer() -> MockPrebidMobilePluginRenderer {
        MockPrebidMobilePluginRenderer(name: pluginName, version: pluginVersion)
    }

    private func makeRendererBannerView() -> MockBannerViewWithCustomRenderer {
        let bannerView = MockBannerViewWithCustomRenderer(
            frame: CGRect(origin: .zero, size: adSize),
            configID: "test-id",
            adSize: adSize,
            eventHandler: BannerEventHandlerStandalone()
        )
        bannerView.mockRendererName = pluginName
        bannerView.mockRendererVersion = pluginVersion
        return bannerView
    }

    // Processes all pending main-queue work queued before this call.
    private func flushMainQueue() {
        let exp = expectation(description: "main queue flush")
        DispatchQueue.main.async { exp.fulfill() }
        waitForExpectations(timeout: 1.0)
    }
}

private class RecordingDisplayViewLoadingDelegate: NSObject, DisplayViewLoadingDelegate {
    var loaded: XCTestExpectation?

    func displayViewDidLoadAd(_ displayView: UIView) {
        loaded?.fulfill()
    }

    func displayView(_ displayView: UIView, didFailWithError error: Error) {
        XCTFail("The ad failed to load: \(error)")
    }
}

private extension DisplayView {
    /// The video controls the creative is rendered with, once `loadAd()` has run.
    var renderedAdConfiguration: AdConfiguration? {
        renderingConfiguration?.adConfiguration
    }

    var renderedVideoControls: VideoControlsConfiguration? {
        renderingConfiguration?.adConfiguration.videoControlsConfig
    }
}
