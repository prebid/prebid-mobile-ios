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

class MediationInterstitialAdUnitTest: XCTestCase, MediationBidInfoTestHelpers {
    private let sdkConfiguration: Prebid = {
        let config = Prebid.mock
        try! Host.shared.setHostURL(Prebid.devintServerURL, nonTrackingURLString: nil)
        config.prebidServerAccountId = Prebid.devintAccountID
        return config
    }()
    private let targeting = Targeting.shared
    
    var adObject: MockAdObject?
    var mediationDelegate: PrebidMediationDelegate?
    
    override func setUp() {
        adObject = MockAdObject()
        mediationDelegate = MockMediationUtils(adObject: adObject!)
        super.setUp()
    }
    
    func testDefaultSettings() {
        let adUnit = MediationInterstitialAdUnit(configId: "prebidConfigId", minSizePercentage: CGSize(width: 30, height: 30), mediationDelegate: mediationDelegate!)
        let adUnitConfig = adUnit.adUnitConfig
        
        XCTAssertTrue(adUnitConfig.adConfiguration.isInterstitialAd)
        PBMAssertEq(adUnitConfig.adPosition, .fullScreen)
    }
    
    func testAdFormats() {
        let adUnit = MediationInterstitialAdUnit(configId: "prebidConfigId", mediationDelegate: mediationDelegate!)
        let adUnitConfig = adUnit.adUnitConfig
        
        // Default: multiformat
        XCTAssertEqual(adUnit.adFormats, [.banner, .video])
        XCTAssertEqual(adUnitConfig.adFormats, [.banner, .video])
        XCTAssertEqual(adUnitConfig.adConfiguration.adFormats, [.banner, .video])
        
        // Single format
        adUnit.adFormats = [.video]
        XCTAssertEqual(adUnit.adFormats, [.video])
        XCTAssertEqual(adUnitConfig.adFormats, [.video])
        XCTAssertEqual(adUnitConfig.adConfiguration.adFormats, [.video])
        
        adUnit.adFormats = [.banner]
        XCTAssertEqual(adUnit.adFormats, [.banner])
        XCTAssertEqual(adUnitConfig.adFormats, [.banner])
        XCTAssertEqual(adUnitConfig.adConfiguration.adFormats, [.banner])
        
        // Back to multiformat
        adUnit.adFormats = [.banner, .video]
        XCTAssertEqual(adUnit.adFormats, [.banner, .video])
        XCTAssertEqual(adUnitConfig.adFormats, [.banner, .video])
        XCTAssertEqual(adUnitConfig.adConfiguration.adFormats, [.banner, .video])
    }
    
    func testAdFormatsRejectsEmptySet() {
        let adUnit = MediationInterstitialAdUnit(configId: "prebidConfigId", mediationDelegate: mediationDelegate!)
        let adUnitConfig = adUnit.adUnitConfig
        
        adUnit.adFormats = [.video]
        
        adUnit.adFormats = []
        
        XCTAssertEqual(adUnit.adFormats, [.video], "Empty set must be ignored")
        XCTAssertEqual(adUnitConfig.adFormats, [.video])
        XCTAssertEqual(adUnitConfig.adConfiguration.adFormats, [.video])
    }
    
    func testAdFormatsRejectsUnsupportedFormats() {
        let adUnit = MediationInterstitialAdUnit(configId: "prebidConfigId", mediationDelegate: mediationDelegate!)
        let adUnitConfig = adUnit.adUnitConfig
        
        // Unsupported only
        adUnit.adFormats = [.native]
        XCTAssertEqual(adUnit.adFormats, [.banner, .video], "Native-only set must be ignored")
        XCTAssertEqual(adUnitConfig.adFormats, [.banner, .video])
        XCTAssertEqual(adUnitConfig.adConfiguration.adFormats, [.banner, .video])
        
        // Mixed supported + unsupported must be rejected as a whole
        adUnit.adFormats = [.video, .native]
        XCTAssertEqual(adUnit.adFormats, [.banner, .video], "Set containing native must be ignored entirely")
        XCTAssertEqual(adUnitConfig.adFormats, [.banner, .video])
        XCTAssertEqual(adUnitConfig.adConfiguration.adFormats, [.banner, .video])
        
        // A valid set is still accepted afterwards
        adUnit.adFormats = [.video]
        XCTAssertEqual(adUnit.adFormats, [.video])
        XCTAssertEqual(adUnitConfig.adFormats, [.video])
        XCTAssertEqual(adUnitConfig.adConfiguration.adFormats, [.video])
    }
    
    func testAdObjectSetUpCleanUp() {
        //a good response with a bid
        let connection = MockServerConnection(onPost: [{ (url, data, timeout, callback) in
            callback(BidResponseTransformer.someValidResponse)
        }])
        let initialKeywords = "key1,key2"
        
        adObject!.keywords = initialKeywords
        
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnit = MediationInterstitialAdUnit(configId: configId, minSizePercentage: CGSize(width: 30, height: 30), mediationDelegate: mediationDelegate!)
        
        let asyncExpectation = expectation(description: "fetchDemand executed")
        
        adUnit.fetchDemand(connection: connection,
                           sdkConfiguration: sdkConfiguration,
                           targeting: targeting)
        { [weak self] result in
            XCTAssertEqual(result, .prebidDemandFetchSuccess)
            
            let resultKeywords = self!.adObject!.keywords!
            XCTAssertTrue(resultKeywords.contains("hb_pb:0.10"))
            
            let resultExtras: [AnyHashable : Any] = self!.adObject!.localExtras!
            XCTAssertEqual(resultExtras.count, 3)
            XCTAssertEqual(resultExtras[MockMediationConfigIdKey] as? String, configId)
            let bid = resultExtras[MockMediationAdUnitBidKey] as! NSObject
            XCTAssertTrue(bid.isKind(of: Bid.self))
            
            asyncExpectation.fulfill()
        }
        waitForExpectations(timeout: 1)
        
        //a bad response with the same ad object without bids
        
        let noBidConnection = MockServerConnection(onPost: [{ (url, data, timeout, callback) in
            callback(BidResponseTransformer.serverErrorResponse)
        }])
        
        let asyncExpectation2 = expectation(description: "fetchDemand executed")
        
        adUnit.fetchDemand(connection: noBidConnection,
                           sdkConfiguration: sdkConfiguration,
                           targeting: targeting)
        { [weak self] result in
            XCTAssertEqual(result, .prebidServerError)
            
            let resultKeywords = self!.adObject!.keywords!
            XCTAssertEqual(resultKeywords, initialKeywords)
            let resultExtras: [AnyHashable : Any] = self!.adObject!.localExtras!
            XCTAssertEqual(resultExtras.count, 0)
            
            asyncExpectation2.fulfill()
        }
        waitForExpectations(timeout: 1)
    }
    
    // MARK: - fetchDemandBidInfo

    func testFetchDemandBidInfoProvidesWinningBid() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnit = MediationInterstitialAdUnit(configId: configId, mediationDelegate: mediationDelegate!)

        let bidInfo = fetchBidInfo(adUnit, response: BidResponseTransformer.someValidResponse)

        XCTAssertEqual(bidInfo?.resultCode, .prebidDemandFetchSuccess)
        assertWinningBidEconomics(bidInfo)
        XCTAssertEqual(bidInfo?.targetingKeywords?["hb_pb"], "0.10")

        XCTAssertTrue(adObject!.keywords!.contains("hb_pb:0.10"))
        XCTAssertEqual(adObject!.localExtras?[MockMediationConfigIdKey] as? String, configId)
        XCTAssertTrue(adObject!.localExtras?[MockMediationAdUnitBidKey] is Bid)
    }

    func testFetchDemandBidInfoOnServerError() {
        let adUnit = MediationInterstitialAdUnit(configId: "prebidConfigId", mediationDelegate: mediationDelegate!)

        let bidInfo = fetchBidInfo(adUnit, response: BidResponseTransformer.serverErrorResponse)

        XCTAssertEqual(bidInfo?.resultCode, .prebidServerError)
        XCTAssertNil(bidInfo?.targetingKeywords)
        XCTAssertNil(bidInfo?.price)
        XCTAssertNil(bidInfo?.creativeId)
    }

    func testFetchDemandBidInfoWhenAdObjectSetUpFails() {
        let adUnit = MediationInterstitialAdUnit(configId: "prebidConfigId", mediationDelegate: MockRejectingMediationDelegate())

        let bidInfo = fetchBidInfo(adUnit, response: BidResponseTransformer.someValidResponse)

        XCTAssertEqual(bidInfo?.resultCode, .prebidWrongArguments)
        // Nothing was attached to the ad object, so only the request id is reported
        XCTAssertEqual(bidInfo?.requestId, "B4A2D3F4-41B6-4D37-B68B-EE8893E85C31")
        assertNoBidAttached(bidInfo)
    }

    func testFetchDemandBidInfoReportsOnlyTheAttachedTargeting() {
        let adUnit = MediationInterstitialAdUnit(configId: "prebidConfigId", mediationDelegate: mediationDelegate!)

        let bidInfo = fetchBidInfo(adUnit, response: BidResponseTransformer.twoBiddersResponse)

        // The interstitial attaches the winning bid's targeting only, so the other bidder's keys are not reported
        XCTAssertEqual(bidInfo?.targetingKeywords?["hb_pb"], "0.10")
        XCTAssertNil(bidInfo?.targetingKeywords?["hb_pb_appnexus"])
        XCTAssertTrue(adObject!.keywords!.contains("hb_pb:0.10"))
        XCTAssertFalse(adObject!.keywords!.contains("hb_pb_appnexus"))
    }

    // Same response as the banner's no-bid test: both units must report it the same way.
    func testFetchDemandBidInfoReportsNoTargetingWithoutAWinningBid() {
        let adUnit = MediationInterstitialAdUnit(configId: "prebidConfigId", mediationDelegate: mediationDelegate!)

        let bidInfo = fetchBidInfo(adUnit, response: BidResponseTransformer.bidderKeysOnlyResponse)

        XCTAssertEqual(bidInfo?.resultCode, .prebidDemandNoBids)
        XCTAssertEqual(bidInfo?.requestId, "B4A2D3F4-41B6-4D37-B68B-EE8893E85C31")
        assertNoBidAttached(bidInfo)
        XCTAssertNil(adObject!.keywords)
        XCTAssertNil(adObject!.localExtras)
    }

    func testFetchWhileRequestIsInFlightCompletesWithMisuse() {
        let adUnit = MediationInterstitialAdUnit(configId: "prebidConfigId", mediationDelegate: mediationDelegate!)

        // A first fetch whose request is held until the test answers it
        let heldRequest = HeldRequest()
        let runningFetch = FetchRecorder(expectedCalls: 1)
        adUnit.fetchDemandBidInfo(connection: heldRequest.connection,
                                  sdkConfiguration: sdkConfiguration,
                                  targeting: targeting)
        { bidInfo in
            runningFetch.record(bidInfo)
        }

        let rejected = fetchBidInfo(adUnit, response: BidResponseTransformer.someValidResponse)

        XCTAssertEqual(rejected?.resultCode, .prebidSDKMisusePreviousFetchNotCompletedYet)
        assertNoBidAttached(rejected)
        XCTAssertTrue(runningFetch.results.isEmpty, "The running fetch has not been answered yet")

        // The running fetch is left alone and still reports to its own completion
        heldRequest.respond(with: BidResponseTransformer.someValidResponse, in: self)
        wait(for: [runningFetch.completed], timeout: 1)

        XCTAssertEqual(runningFetch.results.map(\.resultCode), [.prebidDemandFetchSuccess])
        XCTAssertEqual(adObject?.keywords?.contains("hb_pb:0.10"), true)
    }

    func testFetchStartedFromTheCompletionReachesTheRequest() {
        let adUnit = MediationInterstitialAdUnit(configId: "prebidConfigId", mediationDelegate: mediationDelegate!)

        let secondRequestSent = expectation(description: "second bid request sent")
        let connection = MockServerConnection(onPost: [
            { (url, data, timeout, callback) in
                Self.answerFromABackgroundThread(callback)
            },
            { (url, data, timeout, callback) in
                secondRequestSent.fulfill()
                Self.answerFromABackgroundThread(callback)
            }
        ])

        let firstFetch = FetchRecorder(expectedCalls: 1)
        let secondFetch = FetchRecorder(expectedCalls: 1)
        adUnit.fetchDemandBidInfo(connection: connection,
                                  sdkConfiguration: sdkConfiguration,
                                  targeting: targeting)
        { [sdkConfiguration, targeting] bidInfo in
            firstFetch.record(bidInfo)

            // By the time its completion runs, the first fetch no longer counts as in progress
            adUnit.fetchDemandBidInfo(connection: connection,
                                      sdkConfiguration: sdkConfiguration,
                                      targeting: targeting)
            { bidInfo in
                secondFetch.record(bidInfo)
            }
        }

        wait(for: [firstFetch.completed, secondRequestSent, secondFetch.completed], timeout: 1)

        XCTAssertEqual(firstFetch.results.map(\.resultCode), [.prebidDemandFetchSuccess])
        XCTAssertEqual(secondFetch.results.map(\.resultCode), [.prebidDemandFetchSuccess])
    }

    func testBidResponseFromABackgroundThreadSetsUpTheAdObjectOnTheMainThread() {
        let delegate = ThreadRecordingMediationDelegate()
        let adUnit = MediationInterstitialAdUnit(configId: "prebidConfigId", mediationDelegate: delegate)
        let connection = MockServerConnection(onPost: [{ (url, data, timeout, callback) in
            Self.answerFromABackgroundThread(callback)
        }])

        let fetch = FetchRecorder(expectedCalls: 1)
        adUnit.fetchDemandBidInfo(connection: connection,
                                  sdkConfiguration: sdkConfiguration,
                                  targeting: targeting)
        { bidInfo in
            fetch.record(bidInfo)
        }
        wait(for: [fetch.completed], timeout: 1)

        XCTAssertEqual(fetch.results.map(\.resultCode), [.prebidDemandFetchSuccess])
        XCTAssertEqual(delegate.setUpRanOnMainThread, [true])
    }

    /// Answers with a valid bid response from a global queue, as URLSession's delegate queue does.
    private static func answerFromABackgroundThread(_ callback: @escaping PrebidServerResponseCallback) {
        DispatchQueue.global().async {
            callback(BidResponseTransformer.someValidResponse)
        }
    }

    private func fetchBidInfo(_ adUnit: MediationBaseInterstitialAdUnit, response: PrebidServerResponse) -> BidInfo? {
        fetchMediationBidInfo(response: response) { connection, completion in
            adUnit.fetchDemandBidInfo(connection: connection,
                                      sdkConfiguration: sdkConfiguration,
                                      targeting: targeting,
                                      completion: completion)
        }
    }

    func testSetAdPosition() {
        let adUnit = MediationBaseInterstitialAdUnit(
            configId: "test",
            mediationDelegate: MockEmptyPrebidMediationDelegate()
        )
        
        let adUnitConfig = adUnit.adUnitConfig
        
        adUnit.adPosition = .header
        
        XCTAssertEqual(adUnit.adPosition, adUnitConfig.adPosition)
        XCTAssertEqual(adUnitConfig.adPosition, .header)
        
        adUnit.adPosition = .footer
        
        XCTAssertEqual(adUnit.adPosition, adUnitConfig.adPosition)
        XCTAssertEqual(adUnitConfig.adPosition, .footer)
    }
}

/// A mediation delegate that records whether each ad object set-up ran on the main thread.
private final class ThreadRecordingMediationDelegate: PrebidMediationDelegate {
    private(set) var setUpRanOnMainThread: [Bool] = []

    func setUpAdObject(with values: [String: Any]) -> Bool {
        setUpRanOnMainThread.append(Thread.isMainThread)
        return true
    }

    func cleanUpAdObject() {}

    func getAdView() -> UIView? { nil }
}
