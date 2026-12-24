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
@testable @_spi(PBMInternal) import PrebidMobile

class PrebidParameterBuilderTest: XCTestCase {
    
    private let sdkConfiguration = Prebid.mock
    private var targeting: Targeting!
    
    override func setUp() {
        super.setUp()

        targeting = Targeting.shared
        UtilitiesForTesting.resetTargeting(targeting)
    }
    
    override func tearDown() {
        UtilitiesForTesting.resetTargeting(targeting)
        sdkConfiguration.filterOutUncachedBids = false
        Prebid.reset()
    }
    
    func testAdPositionHeader() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 320, height: 50))
        adUnitConfig.adFormats = [.banner]
        
        var bidRequest = buildBidRequest(with: adUnitConfig)
        
        guard let imp = bidRequest.imp.first else {
            XCTFail("No Banner object!")
            return
        }
        
        PBMAssertEq(imp.instl, 0)
        
        guard let banner = imp.banner else {
            XCTFail("No Banner object!")
            return
        }
        XCTAssertNil(banner.pos)
        
        adUnitConfig.adPosition = .header
        
        bidRequest = buildBidRequest(with: adUnitConfig)
        
        XCTAssertEqual(bidRequest.imp.first?.banner?.pos?.intValue, AdPosition.header.rawValue)
        XCTAssertEqual(bidRequest.imp.first?.banner?.pos?.intValue, 4)
    }
    
    func testAdPositionFullScreen() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let interstitialAdUnit = BaseInterstitialAdUnit(
            configID: configId,
            minSizePerc: nil,
            eventHandler: InterstitialEventHandlerStandalone()
        )
        
        let bidRequest = buildBidRequest(with: interstitialAdUnit.adUnitConfig)
        
        guard let imp = bidRequest.imp.first else {
            XCTFail("No Banner object!")
            return
        }
        
        PBMAssertEq(imp.instl, 1)
        
        guard let banner = imp.banner else {
            XCTFail("No Banner object!")
            return
        }
        XCTAssertEqual(banner.pos?.intValue, AdPosition.fullScreen.rawValue)
        XCTAssertEqual(banner.pos?.intValue, 7)
    }
    
    func testAdditionalSizes() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 320, height: 50))
        adUnitConfig.adFormats = [.banner]
        
        var bidRequest = buildBidRequest(with: adUnitConfig)
        
        guard let banner = bidRequest.imp.first?.banner else {
            XCTFail("No Banner object!")
            return
        }
        
        XCTAssertEqual(banner.format.count, 1)
        PBMAssertEq(banner.format.first?.w, 320)
        PBMAssertEq(banner.format.first?.h, 50)
        
        adUnitConfig.additionalSizes = [CGSize(width: 728, height: 90)]
        
        bidRequest = buildBidRequest(with: adUnitConfig)
        
        XCTAssertEqual(bidRequest.imp.first?.banner?.format.count, 2)
        PBMAssertEq(bidRequest.imp.first?.banner?.format[1].w, 728)
        PBMAssertEq(bidRequest.imp.first?.banner?.format[1].h, 90)
    }
    
    func testInterstitialDeviceSizeNotSet() {
        let adUnitConfig = AdUnitConfig(configId: "test-config-id", size: CGSize.zero)
        adUnitConfig.adFormats = [.banner, .video]
        adUnitConfig.adConfiguration.isInterstitialAd = true
        
        let bidRequest = buildBidRequest(with: adUnitConfig)
        
        // If no ad size is specified, the SDK should not assign a device size for interstitials
        XCTAssertEqual(bidRequest.imp.first?.banner?.format.count, 0)
        
        XCTAssertNil(bidRequest.imp.first?.video?.w)
        XCTAssertNil(bidRequest.imp.first?.video?.h)
    }
    
    func testVideo() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 320, height: 50))
        adUnitConfig.adFormats = [.video]
        adUnitConfig.adPosition = .header
        
        let parameters = VideoParameters(mimes: [])
        parameters.linearity = 1
        parameters.placement = .Interstitial
        parameters.plcmnt = .Interstitial
        parameters.api = [Signals.Api.MRAID_1]
        parameters.minDuration = 1
        parameters.maxDuration = 10
        parameters.minBitrate = 1
        parameters.maxBitrate = 10
        parameters.startDelay = Signals.StartDelay.GenericMidRoll
        parameters.battr = [.AudioButton, .SkipButton]
        parameters.isSkippable = false
        
        adUnitConfig.adConfiguration.videoParameters = parameters
        
        let bidRequest = buildBidRequest(with: adUnitConfig)
        
        guard let video = bidRequest.imp.first?.video else {
            XCTFail("No Video object!")
            return
        }
        
        PBMAssertEq(video.linearity, 1)
        PBMAssertEq(video.placement, 5)
        PBMAssertEq(video.plcmt, 3)
        PBMAssertEq(video.w, 320)
        PBMAssertEq(video.h, 50)
        PBMAssertEq(video.api, [3])
        PBMAssertEq(video.minduration, 1)
        PBMAssertEq(video.maxduration, 10)
        PBMAssertEq(video.minbitrate, 1)
        PBMAssertEq(video.maxbitrate, 10)
        PBMAssertEq(video.protocols, [2, 5])
        PBMAssertEq(video.startdelay, -1)
        PBMAssertEq(video.mimes, PrebidConstants.SUPPORTED_VIDEO_MIME_TYPES)
        PBMAssertEq(video.playbackend, 2)
        PBMAssertEq(video.delivery, [3])
        PBMAssertEq(video.battr, [15, 16])
        PBMAssertEq(video.skip, 0)
        XCTAssertEqual(video.pos!.intValue, AdPosition.header.rawValue)
        XCTAssertEqual(video.pos!.intValue, 4)
    }
    
    func testFirstPartyData() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 320, height: 50))
        
        targeting.addBidderToAccessControlList("prebid-mobile")
        targeting.addAppExtData(key: "last_search_keywords", value: "wolf")
        targeting.addAppExtData(key: "last_search_keywords", value: "pet")
        
        let bidRequest = buildBidRequest(with: adUnitConfig)
        
        XCTAssertEqual(bidRequest.extPrebid.dataBidders, ["prebid-mobile"])
        
        let extData = bidRequest.app.ext.data!
        XCTAssertTrue(extData.keys.count == 1)
        let extValues = extData["last_search_keywords"]!.sorted()
        XCTAssertEqual(extValues, ["pet", "wolf"])
    }

    func testPbAdSlot() {
        let testAdSlot = "test ad slot"
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 320, height: 50))

        adUnitConfig.setPbAdSlot(testAdSlot)

        let bidRequest = buildBidRequest(with: adUnitConfig)

        bidRequest.imp.forEach { imp in
            guard let extData = imp.extData as? [String: Any] else {
                XCTFail("ext.data dictionary is nil.")
                return
            }

            XCTAssertEqual(extData["pbadslot"] as? String, testAdSlot)
        }
    }

    /// A nil `pbAdSlot` must *remove* the key from `imp.ext.data`, not store a boxed nil.
    /// The builder writes `nextImp.extData?["pbadslot"] = adConfiguration.getPbAdSlot()`;
    /// assigning a `String?` through `NSMutableDictionary`'s `Any?` subscript relies on
    /// Swift's optional-to-optional conversion to delete the entry, matching the ObjC
    /// original. Injecting the optional into `Any` instead would silently insert a key.
    func testPbAdSlotIsOmittedWhenNil() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 320, height: 50))

        XCTAssertNil(adUnitConfig.getPbAdSlot())

        let bidRequest = buildBidRequest(with: adUnitConfig)

        bidRequest.imp.forEach { imp in
            guard let extData = imp.extData as? [String: Any] else {
                XCTFail("ext.data dictionary is nil.")
                return
            }

            XCTAssertFalse(extData.keys.contains("pbadslot"))
        }
    }

    func testSourceOMID() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 320, height: 50))
        Targeting.shared.omidPartnerName = "Prebid"
        Targeting.shared.omidPartnerVersion = PrebidConstants.PREBID_VERSION
        var bidRequest = buildBidRequest(with: adUnitConfig)

        XCTAssertEqual(bidRequest.source.extOMID.omidpn, "Prebid")
        XCTAssertEqual(bidRequest.source.extOMID.omidpv, PrebidConstants.PREBID_VERSION)

        targeting.omidPartnerVersion = "test omid version"
        targeting.omidPartnerName = "test omid name"

        bidRequest = buildBidRequest(with: adUnitConfig)

        XCTAssertEqual(bidRequest.source.extOMID.omidpn, "test omid name")
        XCTAssertEqual(bidRequest.source.extOMID.omidpv, "test omid version")

        targeting.omidPartnerVersion = nil
        targeting.omidPartnerName = nil
    }

    func testSubjectToCOPPA() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 320, height: 50))

        targeting.subjectToCOPPA = true

        var bidRequest = buildBidRequest(with: adUnitConfig)
        
        XCTAssertEqual(bidRequest.regs.coppa, 1)

        targeting.subjectToCOPPA = false

        bidRequest = buildBidRequest(with: adUnitConfig)

        XCTAssertEqual(bidRequest.regs.coppa, 0)
    }

    func testSubjectToGDPR() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 320, height: 50))

        targeting.subjectToGDPR = true

        let bidRequest = buildBidRequest(with: adUnitConfig)

        guard let extRegs = bidRequest.regs.ext as? [String: Any] else {
            XCTFail()
            return
        }
        XCTAssertEqual(extRegs["gdpr"] as? NSNumber, 1)
    }

    func testGDPRConsentString() {
        let testGDPRConsentString = "test gdpr consent string"

        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 320, height: 50))

        targeting.gdprConsentString = testGDPRConsentString
        
        let bidRequest = buildBidRequest(with: adUnitConfig)

        guard let userExt = bidRequest.user.ext as? [String: Any] else {
            XCTFail()
            return
        }

        XCTAssertEqual(userExt["consent"] as? String, testGDPRConsentString)
    }

    func testStoredBidResponses() {
        Prebid.shared.addStoredBidResponse(bidder: "testBidder", responseId: "testResponseId")

        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 320, height: 50))

        let bidRequest = buildBidRequest(with: adUnitConfig)

        let resultStoredBidResponses = [
            [
                "bidder": "testBidder",
                "id" : "testResponseId"
            ]
        ]

        XCTAssertEqual(bidRequest.extPrebid.storedBidResponses, resultStoredBidResponses)
    }

    // Releasing a BannerView must not drop the app-level stored auction response from the next request.
    func testStoredAuctionResponseIsSentAfterBannerViewIsReleased() {
        let storedAuctionResponse = "app-stored-auction-response"
        Prebid.shared.storedAuctionResponse = storedAuctionResponse
        let adSize = CGSize(width: 320, height: 50)

        weak var weakBanner: BannerView?
        autoreleasepool {
            let bannerView = BannerView(frame: CGRect(origin: .zero, size: adSize), configID: "auid", adSize: adSize)
            weakBanner = bannerView
        }
        XCTAssertNil(weakBanner, "The banner must be deallocated for this test to be meaningful")

        let adUnitConfig = AdUnitConfig(configId: "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4", size: adSize)
        let bidRequest = buildBidRequest(with: adUnitConfig)

        XCTAssertEqual(bidRequest.extPrebid.storedAuctionResponse, storedAuctionResponse)
        XCTAssertEqual(bidRequest.imp.first?.extPrebid.storedAuctionResponse, storedAuctionResponse)
    }
    
    func testAuctionSettingsId() {
        let auctionSettingsId = "test-auction-settings-id"
        Prebid.shared.auctionSettingsId = auctionSettingsId

        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 320, height: 50))

        let requestWithSettingsId = buildBidRequest(with: adUnitConfig)
        XCTAssertNotNil(Prebid.shared.auctionSettingsId)
        XCTAssertEqual(requestWithSettingsId.extPrebid.storedRequestID, auctionSettingsId)
        
        Prebid.reset()
        
        Prebid.shared.prebidServerAccountId = Prebid.devintAccountID
        let requestWithoutSettingsId = buildBidRequest(with: adUnitConfig)
        XCTAssertNil(Prebid.shared.auctionSettingsId)
        XCTAssertEqual(requestWithoutSettingsId.extPrebid.storedRequestID, Prebid.devintAccountID)
        
        Prebid.reset()
        
        Prebid.shared.prebidServerAccountId = Prebid.devintAccountID
        Prebid.shared.auctionSettingsId = auctionSettingsId
        let request = buildBidRequest(with: adUnitConfig)
        XCTAssertNotNil(Prebid.shared.auctionSettingsId)
        XCTAssertNotNil(Prebid.shared.prebidServerAccountId)
        XCTAssertEqual(request.extPrebid.storedRequestID, auctionSettingsId)
    }
    
    func testInvalidAuctionSettingsId() {
        let auctionSettingsId = ""
        Prebid.shared.prebidServerAccountId = Prebid.devintAccountID
        Prebid.shared.auctionSettingsId = auctionSettingsId

        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: .zero)

        let request = buildBidRequest(with: adUnitConfig)
        XCTAssertNotNil(Prebid.shared.prebidServerAccountId)
        XCTAssertNotNil(Prebid.shared.auctionSettingsId)
        XCTAssertEqual(request.extPrebid.storedRequestID, Prebid.devintAccountID)
    }
    
    func testDefaultCaching() {
        XCTAssertFalse(sdkConfiguration.useCacheForReportingWithRenderingAPI)

        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 320, height: 50))

        let bidRequest = buildBidRequest(with: adUnitConfig)
        
        guard bidRequest.extPrebid.cache == nil else {
            XCTFail("Cache should be nil by default.")
            return
        }
    }
    
    func testEnableCaching() {
        sdkConfiguration.useCacheForReportingWithRenderingAPI = true

        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 320, height: 50))

        let bidRequest = buildBidRequest(with: adUnitConfig)
        
        guard let cache = bidRequest.extPrebid.cache else {
            XCTFail("Cache shouldn't be nil if useCacheForReportingWithRenderingAPI is turned on.")
            return
        }
        
        XCTAssertNotNil(cache["bids"])
        XCTAssertNotNil(cache["vastxml"])
    }
    
    func testFilterOutUncachedBidsAloneDoesNotEnableCaching() {
        // filterOutUncachedBids only controls response-side filtering for Original API.
        // It must not, by itself, trigger a cache request; Original API already asks PBS
        // to cache via useCacheForReportingWithRenderingAPI (see testCachingForOriginalAPI).
        sdkConfiguration.useCacheForReportingWithRenderingAPI = false
        sdkConfiguration.filterOutUncachedBids = true

        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 320, height: 50))

        let bidRequest = buildBidRequest(with: adUnitConfig)

        XCTAssertNil(bidRequest.extPrebid.cache, "filterOutUncachedBids alone should not add a cache request object.")
    }
    
    func testCachingForOriginalAPI() {
        // This should not impact on caching the bid in original api
        sdkConfiguration.useCacheForReportingWithRenderingAPI = false
        
        let adUnit = AdUnit(configId: "test", size: CGSize(width: 320, height: 50), adFormats: [.banner])
        let adUnitConfig = adUnit.adUnitConfig
        
        let bidRequest = buildBidRequest(with: adUnitConfig)
        
        guard let cache = bidRequest.extPrebid.cache else {
            XCTFail("Cache shouldn't be nil for original api.")
            return
        }
        
        XCTAssertNotNil(cache["bids"])
        XCTAssertNotNil(cache["vastxml"])
    }
    
    func testDefaultAPISignalsInAllAdUnits() {
        // Original API
        let adUnit = AdUnit(configId: "test", size: CGSize(width: 320, height: 50), adFormats: [.banner])
        
        var bidRequest = buildBidRequest(with: adUnit.adUnitConfig)
        
        bidRequest.imp.forEach {
            // API signals should be nil for original API
            XCTAssertEqual($0.banner?.api, nil)
        }
        
        let apiSignalsAsNumbers = PrebidConstants.supportedRenderingBannerAPISignals.map { NSNumber(value: $0.value) }
        
        // Rendering API
        let renderingBannerAdUnit = BannerView(frame: .init(origin: .zero, size: CGSize(width: 320, height: 50)), configID: "test", adSize: CGSize(width: 320, height: 50))
        bidRequest = buildBidRequest(with: renderingBannerAdUnit.adUnitConfig)
        
        bidRequest.imp.forEach { imp in
            // Supported banner api signals for rendering API is MRAID_1, MRAID_2, MRAID_3, OMID_1
            XCTAssertEqual(imp.banner?.api, apiSignalsAsNumbers)
        }
        
        let redenderingInterstitialAdUnit = BaseInterstitialAdUnit(
            configID: "configID",
            minSizePerc: nil,
            eventHandler: InterstitialEventHandlerStandalone()
        )
        
        bidRequest = buildBidRequest(with: redenderingInterstitialAdUnit.adUnitConfig)
        
        bidRequest.imp.forEach {
            // Supported banner api signals for rendering API is MRAID_1, MRAID_2, MRAID_3, OMID_1
            XCTAssertEqual($0.banner?.api, apiSignalsAsNumbers)
        }
        
        // Mediation API
        let mediationBannerAdUnit = MediationBannerAdUnit(configID: "configId", size: CGSize(width: 320, height: 50), mediationDelegate: MockMediationUtils(adObject: MockAdObject()))
        bidRequest = buildBidRequest(with: mediationBannerAdUnit.adUnitConfig)
        
        bidRequest.imp.forEach {
            // Supported banner api signals for rendering API is MRAID_1, MRAID_2, MRAID_3, OMID_1
            XCTAssertEqual($0.banner?.api, apiSignalsAsNumbers)
        }
        
        let mediationInterstitialAdUnit = MediationBaseInterstitialAdUnit(configId: "configId", mediationDelegate: MockMediationUtils(adObject: MockAdObject()))
        bidRequest = buildBidRequest(with: mediationInterstitialAdUnit.adUnitConfig)
        
        bidRequest.imp.forEach {
            // Supported banner api signals for rendering API is MRAID_1, MRAID_2, MRAID_3, OMID_1
            XCTAssertEqual($0.banner?.api, apiSignalsAsNumbers)
        }
    }
    
    func testDefaultBannerParameters_DisplayBanner_OriginalAPI() {
        let adUnit = BannerAdUnit(configId: "test", size: CGSize(width: 300, height: 250))
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)

        PBMAssertEq(bidRequest.imp.count, 1)
        guard let imp = bidRequest.imp.first else {
            XCTFail("No Imp object!")
            return
        }

        guard let banner = imp.banner else {
            XCTFail("No banner object!")
            return
        }

        XCTAssertEqual(banner.pos, nil)
        XCTAssertEqual(banner.api, nil)
    }
    
    func testDefaultVideoParameters_VideoBanner_OriginalAPI() {
        let adUnit = BannerAdUnit(configId: "configId", size: CGSize(width: 300, height: 250))
        adUnit.adFormats = [.video]
        
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)

        PBMAssertEq(bidRequest.imp.count, 1)
        
        guard let imp = bidRequest.imp.first else {
            XCTFail("No Imp object!")
            return
        }

        guard let video = imp.video else {
            XCTFail("No video object!")
            return
        }

        XCTAssertEqual(video.mimes, nil)
        XCTAssertEqual(video.minduration, nil)
        XCTAssertEqual(video.maxduration, nil)
        XCTAssertEqual(video.startdelay, nil)
        XCTAssertEqual(video.linearity, nil)
        XCTAssertEqual(video.minbitrate, nil)
        XCTAssertEqual(video.maxbitrate, nil)
        XCTAssertEqual(video.playbackmethod, nil)
        XCTAssertEqual(video.playbackend, nil)
        XCTAssertEqual(video.protocols, nil)
        XCTAssertEqual(video.playbackend, nil)
        XCTAssertEqual(video.delivery, [3])
        XCTAssertEqual(video.pos, nil)
        XCTAssertEqual(video.api, nil)
        XCTAssertEqual(video.placement, nil)
        XCTAssertEqual(video.plcmt, nil)
        XCTAssertEqual(video.w, 300)
        XCTAssertEqual(video.h, 250)
        XCTAssertEqual(video.battr, nil)
    }
    
    func testDefaultBannerParameters_DisplayInterstitial_OriginalAPI() {
        let adUnit = InterstitialAdUnit(configId: "test")
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)

        PBMAssertEq(bidRequest.imp.count, 1)
        guard let imp = bidRequest.imp.first else {
            XCTFail("No Imp object!")
            return
        }

        guard let banner = imp.banner else {
            XCTFail("No banner object!")
            return
        }

        XCTAssertEqual(banner.pos, 7)
    }
    
    func testDefaultVideoParameters_VideoInterstitial_OriginalAPI() {
        let adUnit = InterstitialAdUnit(configId: "test")
        adUnit.adFormats = [.video]
        
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)

        guard let imp = bidRequest.imp.first else {
            XCTFail("No Imp object!")
            return
        }

        guard let video = imp.video else {
            XCTFail("No video object!")
            return
        }

        XCTAssertEqual(video.mimes, nil)
        XCTAssertEqual(video.minduration, nil)
        XCTAssertEqual(video.maxduration, nil)
        XCTAssertEqual(video.maxduration, nil)
        XCTAssertEqual(video.minbitrate, nil)
        XCTAssertEqual(video.maxbitrate, nil)
        XCTAssertEqual(video.playbackmethod, nil)
        XCTAssertEqual(video.playbackend, nil)
        XCTAssertEqual(video.linearity, nil)
        XCTAssertEqual(video.protocols, nil)
        XCTAssertEqual(video.playbackend, nil)
        XCTAssertEqual(video.delivery, [3])
        XCTAssertEqual(video.pos, 7)
        XCTAssertEqual(video.placement, 5)
        XCTAssertEqual(video.plcmt, 3)
        XCTAssertEqual(video.api, nil)
        XCTAssertEqual(video.battr, nil)
    }
    
    func testDefaultVideoParameters_VideoRewarded_OriginalAPI() {
        let adUnit = RewardedVideoAdUnit(configId: "test")
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)

        guard let imp = bidRequest.imp.first else {
            XCTFail("No Imp object!")
            return
        }

        guard let video = imp.video else {
            XCTFail("No video object!")
            return
        }

        XCTAssertEqual(video.mimes, nil)
        XCTAssertEqual(video.minduration, nil)
        XCTAssertEqual(video.maxduration, nil)
        XCTAssertEqual(video.maxduration, nil)
        XCTAssertEqual(video.minbitrate, nil)
        XCTAssertEqual(video.maxbitrate, nil)
        XCTAssertEqual(video.playbackmethod, nil)
        XCTAssertEqual(video.playbackend, nil)
        XCTAssertEqual(video.linearity, nil)
        XCTAssertEqual(video.protocols, nil)
        XCTAssertEqual(video.playbackend, nil)
        XCTAssertEqual(video.delivery, [3])
        XCTAssertEqual(video.pos, 7)
        XCTAssertEqual(video.placement, 5)
        XCTAssertEqual(video.plcmt, 3)
        XCTAssertEqual(video.api, nil)
        XCTAssertEqual(video.battr, nil)
    }

    func testDefaultVideoParameters_RenderingAPI() {
        let adUnit = BannerView(frame: CGRect(origin: .zero, size: CGSize(width: 300, height: 250)), configID: "configId", adSize: CGSize(width: 300, height: 250))
        adUnit.adFormats = [.video]
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)

        //Check that this is counted as an interstitial
        PBMAssertEq(bidRequest.imp.count, 1)
        guard let imp = bidRequest.imp.first else {
            XCTFail("No Imp object!")
            return
        }

        guard let video = imp.video else {
            XCTFail("No video object!")
            return
        }

        PBMAssertEq(video.mimes, PrebidConstants.SUPPORTED_VIDEO_MIME_TYPES)
        PBMAssertEq(video.protocols, [2,5])
        PBMAssertEq(video.delivery!, [3])
        PBMAssertEq(video.pos, 7)
        PBMAssertEq(video.playbackend, 2)
    }

    func testParameterBuilderInterstitialVAST() {
        let adUnit = BaseInterstitialAdUnit(
            configID: "configID",
            minSizePerc: nil,
            eventHandler: InterstitialEventHandlerStandalone()
        )
        
        adUnit.adUnitConfig.adFormats = [.video]
        
        let adConfiguration = adUnit.adUnitConfig.adConfiguration
        let parameters = VideoParameters(mimes: [])
        parameters.placement = .Interstitial
        parameters.plcmnt = .Interstitial
        parameters.linearity = 1
        parameters.battr = [.InBanner_Autoplay, .InBanner_UserInitiated]
        parameters.isSkippable = true
        adConfiguration.videoParameters = parameters

        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)

        //Check that this is counted as an interstitial
        PBMAssertEq(bidRequest.imp.count, 1)
        guard let imp = bidRequest.imp.first else {
            XCTFail("No Imp object!")
            return
        }

        PBMAssertEq(imp.instl, 1)

        guard let video = imp.video else {
            XCTFail("No video object!")
            return
        }

        PBMAssertEq(video.mimes, PrebidConstants.SUPPORTED_VIDEO_MIME_TYPES)
        PBMAssertEq(video.protocols, [2,5])
        PBMAssertEq(video.delivery!, [3])
        PBMAssertEq(video.pos, 7)
        PBMAssertEq(video.battr, [6, 7])
        PBMAssertEq(video.skip, 1)
        PBMAssertEq(video.playbackend, 1)
    }

    func testParameterBuilderOutstream() {
        let adUnit = BannerView(frame: CGRect(origin: .zero, size: CGSize(width: 300, height: 250)), configID: "configID", adSize: CGSize(width: 300, height: 250))

        let adConfiguration = adUnit.adUnitConfig.adConfiguration
        adConfiguration.adFormats = [.video]
        adConfiguration.size = CGSize(width: 300, height: 250)


        // Run the Builder
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)

        PBMAssertEq(bidRequest.imp.count, 1)
        guard let imp = bidRequest.imp.first else {
            XCTFail("No Imp object!")
            return
        }
        PBMAssertEq(imp.instl, 0)

        guard let video = imp.video else {
            XCTFail("No video object!")
            return
        }

        PBMAssertEq(video.mimes, PrebidConstants.SUPPORTED_VIDEO_MIME_TYPES)
        PBMAssertEq(video.protocols, [2,5])
        XCTAssertNil(video.placement)
        XCTAssertNil(video.plcmt)

        PBMAssertEq(video.delivery!, [3])
        PBMAssertEq(video.pos, 7)
        PBMAssertEq(video.playbackend, 2)
    }

    func testBannerParameters() {
        // Original API
        let adUnit = AdUnit(configId: "test", size: CGSize(width: 320, height: 50), adFormats: [.banner])
        adUnit.adUnitConfig.adFormats = [.banner]

        let bannerParameters = BannerParameters()
        bannerParameters.api = [.MRAID_1, .MRAID_2, .MRAID_3, .OMID_1, .ORMMA, .VPAID_1, .VPAID_2, .ORMMA]

        adUnit.adUnitConfig.adConfiguration.bannerParameters = bannerParameters

        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)

        bidRequest.imp.forEach {
            XCTAssertEqual($0.banner?.api, [3, 5, 6, 7, 4, 1, 2, 4])
        }
    }

    func testVideoParameters() {
        // Original API
        let adUnit = AdUnit(
            configId: "test",
            size: CGSize(width: 300, height: 250),
            adFormats: [.banner]
        )
        
        adUnit.adUnitConfig.adFormats = [.video]

        let videoParamters = VideoParameters(mimes: [])
        videoParamters.api = [.MRAID_1, .MRAID_2, .MRAID_3, .OMID_1, .ORMMA, .VPAID_1, .VPAID_2, .ORMMA]
        videoParamters.maxBitrate = 1500
        videoParamters.minBitrate = 30
        videoParamters.maxDuration = 60
        videoParamters.minDuration = 30
        videoParamters.mimes = ["video/mp4"]
        videoParamters.playbackMethod = [.AutoPlaySoundOn]
        videoParamters.protocols = [.VAST_1_0, .VAST_2_0, .VAST_3_0]
        videoParamters.startDelay = .GenericMidRoll
        videoParamters.placement = .InBanner
        videoParamters.plcmnt = .AccompanyingContent
        videoParamters.linearity = 1
        videoParamters.battr = [.AudioButton, .InBanner_Autoplay, .Shaky, .Flashing, .Smileys]

        adUnit.adUnitConfig.adConfiguration.videoParameters = videoParamters

        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)

        bidRequest.imp.forEach {
            XCTAssertEqual($0.video?.api, [3, 5, 6, 7, 4, 1, 2, 4])
            XCTAssertEqual($0.video?.maxbitrate, 1500)
            XCTAssertEqual($0.video?.minbitrate, 30)
            XCTAssertEqual($0.video?.maxduration, 60)
            XCTAssertEqual($0.video?.minduration, 30)
            XCTAssertEqual($0.video?.mimes, ["video/mp4"])
            XCTAssertEqual($0.video?.playbackmethod, [1])
            XCTAssertEqual($0.video?.protocols, [1, 2, 3])
            XCTAssertEqual($0.video?.startdelay, -1)
            XCTAssertEqual($0.video?.placement, 2)
            XCTAssertEqual($0.video?.plcmt, 2)
            XCTAssertEqual($0.video?.linearity, 1)
            XCTAssertEqual($0.video?.battr, [15, 6, 10])
        }
    }
    
    func testVideoParametersSkippable_isInteger() throws {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 320, height: 50))
        adUnitConfig.adFormats = [.video]
        adUnitConfig.adPosition = .header
        
        let parameters = VideoParameters(mimes: [])
        parameters.isSkippable = true
        
        adUnitConfig.adConfiguration.videoParameters = parameters
        
        let bidRequest = buildBidRequest(with: adUnitConfig)
        
        guard let video = bidRequest.imp.first?.video else {
            XCTFail("No Video object!")
            return
        }
                
        let skip = try XCTUnwrap(video.skip)
        let encodedType = String(cString: skip.objCType)
        // "c" - BOOL type, "q" - NSInteger type
        if encodedType == "c" && (skip == 0 || skip == 1) {
            XCTFail("Enclosing type is BOOL")
            return
        }
        
        PBMAssertEq(video.skip, 1)
    }
        
    func testIncludeFormatOnMultiformatAdUnit() {
        let adUnit = BannerAdUnit(configId: "test", size: CGSize(width: 300, height: 250))
        adUnit.adUnitConfig.adFormats = [.banner]
        var bidRequest = buildBidRequest(with: adUnit.adUnitConfig)
        XCTAssertNil(bidRequest.extPrebid.targeting["includeformat"])
        
        adUnit.adUnitConfig.adFormats = [.banner, .video]
        bidRequest = buildBidRequest(with: adUnit.adUnitConfig)
        XCTAssert(bidRequest.extPrebid.targeting["includeformat"] as! Bool == true)
    }

    func testMultiformatBannerView() {
        let size = CGSize(width: 300, height: 250)
        let bannerView = BannerView(frame: CGRect(origin: .zero, size: size), configID: "configID", adSize: size)
        bannerView.adFormats = [.banner, .video]
        
        let bidRequest = buildBidRequest(with: bannerView.adUnitConfig)
        
        // includeformat makes PBS return hb_format so ad server line items can target the winning format
        XCTAssertEqual(bidRequest.extPrebid.targeting["includeformat"] as? Bool, true)
        
        PBMAssertEq(bidRequest.imp.count, 1)
        guard let imp = bidRequest.imp.first else {
            XCTFail("No Imp object!")
            return
        }
        PBMAssertEq(imp.instl, 0)
        XCTAssertNil(imp.native)
        
        // imp.banner carries the ad size and rendering API signals
        guard let banner = imp.banner else {
            XCTFail("No banner object!")
            return
        }
        PBMAssertEq(banner.format.count, 1)
        PBMAssertEq(banner.format.first?.w, 300)
        PBMAssertEq(banner.format.first?.h, 250)
        PBMAssertEq(banner.api, PrebidConstants.supportedRenderingBannerAPISignals.map { NSNumber(value: $0.value) })
        
        // imp.video carries the outstream defaults for the same size
        guard let video = imp.video else {
            XCTFail("No video object!")
            return
        }
        PBMAssertEq(video.w, 300)
        PBMAssertEq(video.h, 250)
        PBMAssertEq(video.mimes, PrebidConstants.SUPPORTED_VIDEO_MIME_TYPES)
        PBMAssertEq(video.protocols, [2,5])
        PBMAssertEq(video.delivery!, [3])
        PBMAssertEq(video.pos, 7)
        PBMAssertEq(video.playbackend, 2)
    }
    
    func testMultiformatMediationBannerAdUnit() {
        let size = CGSize(width: 320, height: 50)
        let adUnit = MediationBannerAdUnit(configID: "configID", size: size, mediationDelegate: MockMediationUtils(adObject: MockAdObject()))
        adUnit.adFormats = [.banner, .video]
        
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)
        
        XCTAssertEqual(bidRequest.extPrebid.targeting["includeformat"] as? Bool, true)
        
        PBMAssertEq(bidRequest.imp.count, 1)
        guard let imp = bidRequest.imp.first else {
            XCTFail("No Imp object!")
            return
        }
        XCTAssertNotNil(imp.banner)
        XCTAssertNotNil(imp.video)
        XCTAssertNil(imp.native)
        PBMAssertEq(imp.banner?.format.first?.w, 320)
        PBMAssertEq(imp.banner?.format.first?.h, 50)
        PBMAssertEq(imp.video?.w, 320)
        PBMAssertEq(imp.video?.h, 50)
    }
    
    func testIncludewinnersAndIncludeBidderKeysAreNil() {
        //Default value
        Prebid.shared.includeWinners = false
        Prebid.shared.includeBidderKeys = false

        let adUnit = BannerAdUnit(configId: "test", size: CGSize(width: 300, height: 250))
        adUnit.adUnitConfig.adFormats = [.banner]
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)
        XCTAssertNil(bidRequest.extPrebid.targeting["includewinners"])
        XCTAssertNil(bidRequest.extPrebid.targeting["includebidderkeys"])
    }

    
    func testIncludewinnersAndIncludeBidderKeysAreNotNil() {
        //Default value
        Prebid.shared.includeWinners = true
        Prebid.shared.includeBidderKeys = true

        let adUnit = BannerAdUnit(configId: "test", size: CGSize(width: 300, height: 250))
        adUnit.adUnitConfig.adFormats = [.banner]
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)
        XCTAssertNotNil(bidRequest.extPrebid.targeting["includewinners"])
        XCTAssertNotNil(bidRequest.extPrebid.targeting["includebidderkeys"])
    }
    
    
    func testIncludeWinnersFlagIsTrue() {
        Prebid.shared.includeWinners = true

        let adUnit = BannerAdUnit(configId: "test", size: CGSize(width: 300, height: 250))
        adUnit.adUnitConfig.adFormats = [.banner]
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)

        XCTAssertNotNil(bidRequest.extPrebid.targeting["includewinners"])
        XCTAssert(bidRequest.extPrebid.targeting["includewinners"] as! Bool == true)
    }

    
    func testIncludeBidderKeys() {
        Prebid.shared.includeBidderKeys = true
        
        let adUnit = BannerAdUnit(configId: "test", size: CGSize(width: 300, height: 250))
        adUnit.adUnitConfig.adFormats = [.banner]
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)

        XCTAssertNotNil(bidRequest.extPrebid.targeting["includebidderkeys"])
        XCTAssert(bidRequest.extPrebid.targeting["includebidderkeys"] as! Bool == true)
    }
    
    func testGPID() {
        let gpid = "/12345/home_screen#identifier"
        let adUnit = AdUnit(configId: "test", size: CGSize.zero, adFormats: [.banner])
        adUnit.setGPID(gpid)
        
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)
        for imp in bidRequest.imp {
            XCTAssertEqual(imp.extGPID, gpid)
        }
    }
    
    func testExtPrebidSDKRenderers() {
        let mockRenderer1 = MockPrebidMobilePluginRenderer(name: "MockRenderer1", version: "0.0.1")
        let mockRenderer2 = MockPrebidMobilePluginRenderer(name: "MockRenderer2", version: "0.0.2")
        let mockRenderer3 = MockPrebidMobilePluginRenderer(name: "MockRenderer3", version: "0.0.3")
        
        PrebidMobilePluginRegister.shared.registerPlugin(mockRenderer1)
        PrebidMobilePluginRegister.shared.registerPlugin(mockRenderer2)
        PrebidMobilePluginRegister.shared.registerPlugin(mockRenderer3)
        
        let adUnitConfig = AdUnitConfig(configId: "test")
        let bidRequest = buildBidRequest(with: adUnitConfig)
        let realResult = bidRequest.extPrebid.sdkRenderers
        
        XCTAssert(realResult?.count == 3)
    }
    
    func testExtPrebidSDKRenderers_OriginalAPI() {
        let mockRenderer1 = MockPrebidMobilePluginRenderer(name: "MockRenderer1", version: "0.0.1")
        let mockRenderer2 = MockPrebidMobilePluginRenderer(name: "MockRenderer2", version: "0.0.2")
        let mockRenderer3 = MockPrebidMobilePluginRenderer(name: "MockRenderer3", version: "0.0.3")
        
        PrebidMobilePluginRegister.shared.registerPlugin(mockRenderer1)
        PrebidMobilePluginRegister.shared.registerPlugin(mockRenderer2)
        PrebidMobilePluginRegister.shared.registerPlugin(mockRenderer3)
        
        let adUnit = AdUnit(configId: "test", size: CGSize.zero, adFormats: [.banner])
        
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)
        XCTAssertNil(bidRequest.extPrebid.sdkRenderers)
    }
    
    func testBannerParamsAdSizesNoBannerParametersSizes() throws {
        let adUnit = BannerAdUnit(configId: "test", size: CGSize(width: 320, height: 50))
        adUnit.adUnitConfig.adFormats = [.banner]
        
        let bannerParameters = BannerParameters()
        adUnit.adUnitConfig.adConfiguration.bannerParameters = bannerParameters
        
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)
        
        let banner = try XCTUnwrap(bidRequest.imp.first?.banner)
        XCTAssertEqual(banner.format.count, 1)
        PBMAssertEq(banner.format.first?.w, 320)
        PBMAssertEq(banner.format.first?.h, 50)
    }

    func testBannerParamsSingleAdSize() throws {
        let adUnit = BannerAdUnit(configId: "test", size: CGSize(width: 320, height: 50))
        adUnit.adUnitConfig.adFormats = [.banner]
        
        let bannerParameters = BannerParameters()
        bannerParameters.adSizes = [CGSize(width: 300, height: 250)]
        adUnit.adUnitConfig.adConfiguration.bannerParameters = bannerParameters
        
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)
        
        let banner = try XCTUnwrap(bidRequest.imp.first?.banner)
        XCTAssertEqual(banner.format.count, 2)
        XCTAssertTrue(banner.format.contains { $0.w == 320 && $0.h == 50 })
        XCTAssertTrue(banner.format.contains { $0.w == 300 && $0.h == 250 })
    }

    func testBannerParamsMultipleAdSizes() throws {
        let adUnit = BannerAdUnit(configId: "test", size: CGSize(width: 320, height: 50))
        adUnit.adUnitConfig.adFormats = [.banner]
        
        let bannerParameters = BannerParameters()
        bannerParameters.adSizes = [
            CGSize(width: 320, height: 480),
            CGSize(width: 320, height: 460)
        ]
        adUnit.adUnitConfig.adConfiguration.bannerParameters = bannerParameters
        
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)
        
        let banner = try XCTUnwrap(bidRequest.imp.first?.banner)
        XCTAssertEqual(banner.format.count, 3)
        XCTAssertTrue(banner.format.contains { $0.w == 320 && $0.h == 50 })
        XCTAssertTrue(banner.format.contains { $0.w == 320 && $0.h == 480 })
        XCTAssertTrue(banner.format.contains { $0.w == 320 && $0.h == 460 })
    }

    func testBannerParamsAdSizesWithDuplicates() throws {
        let adUnit = BannerAdUnit(configId: "test", size: CGSize(width: 320, height: 50))
        adUnit.adUnitConfig.adFormats = [.banner]
        
        let bannerParameters = BannerParameters()
        // 320x50 is the same as adConfiguration.adSize — should appear only once
        bannerParameters.adSizes = [
            CGSize(width: 320, height: 50),
            CGSize(width: 300, height: 250)
        ]
        adUnit.adUnitConfig.adConfiguration.bannerParameters = bannerParameters
        
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)
        
        let banner = try XCTUnwrap(bidRequest.imp.first?.banner)
        XCTAssertEqual(banner.format.count, 2)
        XCTAssertEqual(banner.format.filter { $0.w == 320 && $0.h == 50 }.count, 1)
        XCTAssertTrue(banner.format.contains { $0.w == 300 && $0.h == 250 })
    }

    func testBannerParamsAdSizesDuplicatesWithinBannerParams() throws {
        let adUnit = BannerAdUnit(configId: "test", size: CGSize(width: 320, height: 50))
        adUnit.adUnitConfig.adFormats = [.banner]
        
        let bannerParameters = BannerParameters()
        bannerParameters.adSizes = [
            CGSize(width: 300, height: 250),
            CGSize(width: 300, height: 250) // duplicate
        ]
        adUnit.adUnitConfig.adConfiguration.bannerParameters = bannerParameters
        
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)
        
        let banner = try XCTUnwrap(bidRequest.imp.first?.banner)
        XCTAssertEqual(banner.format.count, 2)
        XCTAssertEqual(banner.format.filter { $0.w == 300 && $0.h == 250 }.count, 1)
    }

    func testBannerParamsAdSizesMergedWithAdditionalSizes() throws {
        let adUnit = BannerAdUnit(configId: "test", size: CGSize(width: 320, height: 50))
        adUnit.adUnitConfig.adFormats = [.banner]
        adUnit.adUnitConfig.additionalSizes = [CGSize(width: 728, height: 90)]
        
        let bannerParameters = BannerParameters()
        bannerParameters.adSizes = [
            CGSize(width: 300, height: 250),
            CGSize(width: 728, height: 90) // duplicate
        ]
        adUnit.adUnitConfig.adConfiguration.bannerParameters = bannerParameters
        
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)
        
        let banner = try XCTUnwrap(bidRequest.imp.first?.banner)
        XCTAssertEqual(banner.format.count, 3)
        XCTAssertEqual(banner.format.filter { $0.w == 728 && $0.h == 90 }.count, 1)
        XCTAssertTrue(banner.format.contains { $0.w == 320 && $0.h == 50 })
        XCTAssertTrue(banner.format.contains { $0.w == 300 && $0.h == 250 })
    }

    func testInterstitialBannerParamsMultipleAdSizes() throws {
        let adUnit = InterstitialAdUnit(configId: "test")
        adUnit.adUnitConfig.adFormats = [.banner]
        
        let bannerParameters = BannerParameters()
        bannerParameters.adSizes = [
            CGSize(width: 320, height: 480),
            CGSize(width: 320, height: 460)
        ]
        adUnit.adUnitConfig.adConfiguration.bannerParameters = bannerParameters
        
        let bidRequest = buildBidRequest(with: adUnit.adUnitConfig)
        
        let imp = try XCTUnwrap(bidRequest.imp.first)
        XCTAssertEqual(imp.instl, 1)

        let banner = try XCTUnwrap(imp.banner)
        XCTAssertEqual(banner.format.count, 2)
        XCTAssertTrue(banner.format.contains { $0.w == 320 && $0.h == 480 })
        XCTAssertTrue(banner.format.contains { $0.w == 320 && $0.h == 460 })
    }

    func testRewardedPrebidRequest_RequestsAnInterstitial() throws {
        let adUnit = PrebidAdUnit(configId: "test")
        let request = PrebidRequest(videoParameters: VideoParameters(mimes: ["video/mp4"]), isRewarded: true)

        let configured = expectation(description: "The request was applied to the ad unit")
        adUnit.fetchDemand(request: request) { _ in
            configured.fulfill()
        }
        wait(for: [configured], timeout: 5)

        let bidRequest = buildBidRequest(with: adUnit.getConfiguration())

        let imp = try XCTUnwrap(bidRequest.imp.first)
        XCTAssertEqual(imp.instl, 1)
        XCTAssertEqual(imp.rewarded, 1)
    }

    func testRewardedVideoAdUnit_OriginalAPI_RequestsRewardedInventory() throws {
        let rewardedImp = try XCTUnwrap(buildBidRequest(with: RewardedVideoAdUnit(configId: "test").adUnitConfig).imp.first)
        XCTAssertEqual(rewardedImp.instl, 1)
        XCTAssertEqual(rewardedImp.rewarded, 1)
        XCTAssertTrue(rewardedImp.extPrebid.isRewardedInventory)

        let interstitialAdUnit = InterstitialAdUnit(configId: "test")
        interstitialAdUnit.adFormats = [.video]
        let interstitialImp = try XCTUnwrap(buildBidRequest(with: interstitialAdUnit.adUnitConfig).imp.first)
        XCTAssertNil(interstitialImp.rewarded)
        XCTAssertFalse(interstitialImp.extPrebid.isRewardedInventory)
    }

    func testBannerWithoutSizes_WarnsUnlessFullScreen() throws {
        let logToFile = LogToFileLock()

        let withoutSizes = AdUnitConfig(configId: "test")
        withoutSizes.adFormats = [.banner, .video]

        let withAdUnitSize = AdUnitConfig(configId: "test", size: CGSize(width: 320, height: 50))

        let withParameterSizes = AdUnitConfig(configId: "test")
        let bannerParameters = BannerParameters()
        bannerParameters.adSizes = [CGSize(width: 300, height: 250)]
        withParameterSizes.adConfiguration.bannerParameters = bannerParameters

        let videoOnly = AdUnitConfig(configId: "test")
        videoOnly.adFormats = [.video]

        for config in [withAdUnitSize, withParameterSizes, videoOnly, InterstitialAdUnit(configId: "test").adUnitConfig] {
            _ = buildBidRequest(with: config)
        }
        XCTAssertEqual(missingBannerSizesWarningsCount(), 0)

        let bidRequest = buildBidRequest(with: withoutSizes)
        XCTAssertEqual(missingBannerSizesWarningsCount(), 1)
        XCTAssertNotNil(bidRequest.imp.first?.banner, "Only a warning: the banner is still sent")

        // Once per configuration, not on every request.
        _ = buildBidRequest(with: withoutSizes)
        _ = buildBidRequest(with: try XCTUnwrap(withoutSizes.copy() as? AdUnitConfig))
        XCTAssertEqual(missingBannerSizesWarningsCount(), 1)

        withExtendedLifetime(logToFile) {}
    }

    // MARK: - Helpers

    private func missingBannerSizesWarningsCount() -> Int {
        (Log.getLogFileAsString() ?? "").components(separatedBy: "The banner has no sizes").count - 1
    }
    
    func buildBidRequest(with adUnitConfig: AdUnitConfig) -> ORTBBidRequest {
        let bidRequest = ORTBBidRequest()
        BasicParameterBuilder(
            adConfiguration: adUnitConfig.adConfiguration,
            sdkConfiguration: sdkConfiguration,
            sdkVersion: "MOCK_SDK_VERSION",
            targeting: targeting
        )
        .build(bidRequest)
        
        DeviceInfoParameterBuilder(
            deviceAccessManager: MockDeviceAccessManager(rootViewController: nil)
        )
        .build(bidRequest)

        // Owns regs.ext["gdpr"] / regs.ext["us_privacy"] / user.ext["consent"]. Kept in the same
        // position relative to the other builders as in ParameterBuilderService.
        UserConsentParameterBuilder()
            .build(bidRequest)

        PrebidParameterBuilder(
            adConfiguration: adUnitConfig,
            sdkConfiguration: sdkConfiguration,
            targeting: targeting,
            userAgentService: MockUserAgentService()
        )
        .build(bidRequest)
        
        return bidRequest
    }
}
