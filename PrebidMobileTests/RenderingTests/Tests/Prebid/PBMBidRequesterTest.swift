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

class PBMBidRequesterTest: XCTestCase {
    private var sdkConfiguration: Prebid!
    private let targeting = Targeting.shared
    
    override func setUp() {
        super.setUp()
        sdkConfiguration = Prebid.mock
        try! Host.shared.setHostURL(Prebid.devintServerURL, nonTrackingURLString: nil)
        sdkConfiguration.prebidServerAccountId = Prebid.devintAccountID
    }
    
    override func tearDown() {
        sdkConfiguration.filterOutUncachedBids = false
        // `Prebid.mock` is `Prebid.shared`: restore the default timeout for the tests that follow
        sdkConfiguration.timeoutMillis = 2000
        sdkConfiguration = nil
        super.tearDown()
    }
    
    func testBanner_300x250() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 300, height: 250))
        let connection = MockServerConnection(onPost: [{ (url, data, timeout, callback) in
            callback(BidResponseTransformer.someValidResponse)
        }])
        let requester = Factory.createBidRequester(connection: connection,
                                                   sdkConfiguration: sdkConfiguration,
                                                   targeting: targeting,
                                                   adUnitConfiguration: adUnitConfig)
        
        let exp = expectation(description: "exp")
        requester.requestBids { (bidResponse, error) in
            exp.fulfill()
            if let error = error {
                XCTFail(error.localizedDescription)
                return
            }
            XCTAssertNotNil(bidResponse)
        }
        
        waitForExpectations(timeout: 5)
    }
    
    func testBanner_requireServerCacheAndNoCachedBids_returnsNoBidsError() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 300, height: 250))
        adUnitConfig.adConfiguration.isOriginalAPI = true
        let connection = MockServerConnection(onPost: [{ (url, data, timeout, callback) in
            callback(BidResponseTransformer.makeValidResponse(bidPrice: 0.1))
        }])
        let requester = Factory.createBidRequester(connection: connection,
                                                   sdkConfiguration: sdkConfiguration,
                                                   targeting: targeting,
                                                   adUnitConfiguration: adUnitConfig)
        sdkConfiguration.filterOutUncachedBids = true

        let exp = expectation(description: "exp")
        requester.requestBids { (bidResponse, error) in
            XCTAssertNil(bidResponse)
            XCTAssertEqual(error as NSError?, PBMError.noCachedBids() as NSError?)
            exp.fulfill()
        }

        waitForExpectations(timeout: 5)
    }

    func testBanner_requireServerCacheAndNoBids_returnsNoWinningBidError() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 300, height: 250))
        adUnitConfig.adConfiguration.isOriginalAPI = true
        let connection = MockServerConnection(onPost: [{ (url, data, timeout, callback) in
            callback(BidResponseTransformer.noWinningBidResponse)
        }])
        let requester = Factory.createBidRequester(connection: connection,
                                                   sdkConfiguration: sdkConfiguration,
                                                   targeting: targeting,
                                                   adUnitConfiguration: adUnitConfig)
        sdkConfiguration.filterOutUncachedBids = true

        let exp = expectation(description: "exp")
        requester.requestBids { (bidResponse, error) in
            XCTAssertNil(bidResponse)
            XCTAssertEqual(error as NSError?, PBMError.noWinningBid() as NSError?)
            exp.fulfill()
        }

        waitForExpectations(timeout: 5)
    }

    func testRenderingAPI_filterOutUncachedBidsEnabled_bidNotFiltered() {
        // filterOutUncachedBids must not affect Rendering API: creatives render directly
        // from the bid's own markup and never depend on Prebid Cache.
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 300, height: 250))
        adUnitConfig.adConfiguration.isOriginalAPI = false
        let connection = MockServerConnection(onPost: [{ (url, data, timeout, callback) in
            callback(BidResponseTransformer.makeValidResponse(bidPrice: 0.1))
        }])
        let requester = Factory.createBidRequester(connection: connection,
                                                   sdkConfiguration: sdkConfiguration,
                                                   targeting: targeting,
                                                   adUnitConfiguration: adUnitConfig)
        sdkConfiguration.filterOutUncachedBids = true

        let exp = expectation(description: "exp")
        requester.requestBids { (bidResponse, error) in
            XCTAssertNil(error)
            XCTAssertNotNil(bidResponse)
            XCTAssertEqual(bidResponse?.allBids?.count, 1)
            exp.fulfill()
        }

        waitForExpectations(timeout: 5)
    }
    
    func testBanner_defaultServerCacheRequirementAndNoCachedBids_returnsBidResponse() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 300, height: 250))
        let connection = MockServerConnection(onPost: [{ (url, data, timeout, callback) in
            callback(BidResponseTransformer.makeValidResponse(bidPrice: 0.1))
        }])
        let requester = Factory.createBidRequester(connection: connection,
                                                   sdkConfiguration: sdkConfiguration,
                                                   targeting: targeting,
                                                   adUnitConfiguration: adUnitConfig)
        
        let exp = expectation(description: "exp")
        requester.requestBids { (bidResponse, error) in
            XCTAssertNil(error)
            XCTAssertNotNil(bidResponse)
            XCTAssertEqual(bidResponse?.allBids?.count, 1)
            exp.fulfill()
        }
        
        waitForExpectations(timeout: 5)
    }
    
    func testBanner_requireServerCacheAndCachedBid_returnsBidResponse() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 300, height: 250))
        adUnitConfig.adConfiguration.isOriginalAPI = true
        let connection = MockServerConnection(onPost: [{ (url, data, timeout, callback) in
            guard let responseBody = UtilitiesForTesting.loadFileAsStringFromBundle("cached_bid_response.json") else {
                XCTFail("Expected cached_bid_response.json fixture.")
                return
            }
            callback(BidResponseTransformer.buildResponse(responseBody))
        }])
        let requester = Factory.createBidRequester(connection: connection,
                                                   sdkConfiguration: sdkConfiguration,
                                                   targeting: targeting,
                                                   adUnitConfiguration: adUnitConfig)
        sdkConfiguration.filterOutUncachedBids = true
        
        let exp = expectation(description: "exp")
        requester.requestBids { (bidResponse, error) in
            XCTAssertNil(error)
            XCTAssertNotNil(bidResponse)
            XCTAssertEqual(bidResponse?.allBids?.count, 1)
            XCTAssertEqual(bidResponse?.targetingInfo?["hb_cache_id"], "cache-id")
            exp.fulfill()
        }
        
        waitForExpectations(timeout: 5)
    }

    func testBanner_invalidAccountID_noRequest() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 300, height: 250))
        let connection = MockServerConnection()
        let requester = Factory.createBidRequester(connection: connection,
                                                   sdkConfiguration: sdkConfiguration,
                                                   targeting: targeting,
                                                   adUnitConfiguration: adUnitConfig)
        
        sdkConfiguration.prebidServerAccountId = " \t \t  "
        
        let exp = expectation(description: "exp")
        
        requester.requestBids { (bidResponse, error) in
            XCTAssertNil(bidResponse)
            XCTAssertEqual(error as NSError?, PBMError.prebidInvalidAccountId() as NSError?)
            exp.fulfill()
        }
        waitForExpectations(timeout: 5)
    }
    
    func testBanner_invalidAccountID_rejectedByServer() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let accountID = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 300, height: 250))
        let connection = MockServerConnection(onPost: [{ (url, data, timeout, callback) in
            callback(BidResponseTransformer.invalidAccountIDResponse(accountID: accountID))
        }])
        let requester = Factory.createBidRequester(connection: connection,
                                                   sdkConfiguration: sdkConfiguration,
                                                   targeting: targeting,
                                                   adUnitConfiguration: adUnitConfig)
        
        sdkConfiguration.prebidServerAccountId = accountID
        
        let exp = expectation(description: "exp")
        
        requester.requestBids { (bidResponse, error) in
            XCTAssertNil(bidResponse)
            XCTAssertEqual(error as NSError?, PBMError.prebidInvalidAccountId() as NSError?)
            exp.fulfill()
        }
        waitForExpectations(timeout: 5)
    }
    
    func testBanner_invalidConfigID_noRequest() {
        let adUnitConfig = AdUnitConfig(configId: " \t \t  ", size: CGSize(width: 300, height: 250))
        let connection = MockServerConnection()
        let requester = Factory.createBidRequester(connection: connection,
                                                   sdkConfiguration: sdkConfiguration,
                                                   targeting: targeting,
                                                   adUnitConfiguration: adUnitConfig)
        
        let exp = expectation(description: "exp")
        
        requester.requestBids { (bidResponse, error) in
            XCTAssertNil(bidResponse)
            XCTAssertEqual(error as NSError?, PBMError.prebidInvalidConfigId() as NSError?)
            exp.fulfill()
        }
        waitForExpectations(timeout: 5)
    }
    
    func testBanner_invalidConfigID_rejectedByServer() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 300, height: 250))
        let connection = MockServerConnection(onPost: [{ (url, data, timeout, callback) in
            callback(BidResponseTransformer.invalidConfigIdResponse(configId: configId))
        }])
        let requester = Factory.createBidRequester(connection: connection,
                                                   sdkConfiguration: sdkConfiguration,
                                                   targeting: targeting,
                                                   adUnitConfiguration: adUnitConfig)
        
        let exp = expectation(description: "exp")
        
        requester.requestBids { (bidResponse, error) in
            XCTAssertNil(bidResponse)
            XCTAssertEqual(error as NSError?, PBMError.prebidInvalidConfigId() as NSError?)
            exp.fulfill()
        }
        waitForExpectations(timeout: 5)
    }
    
    func testBanner_missingResponseId_returnsDeserializationError() {
        let adUnitConfig = AdUnitConfig(configId: "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4", size: CGSize(width: 300, height: 250))
        let connection = MockServerConnection(onPost: [{ (url, data, timeout, callback) in
            callback(BidResponseTransformer.missingIdResponse)
        }])
        let requester = Factory.createBidRequester(connection: connection,
                                                   sdkConfiguration: sdkConfiguration,
                                                   targeting: targeting,
                                                   adUnitConfiguration: adUnitConfig)

        let exp = expectation(description: "exp")

        requester.requestBids { (bidResponse, error) in
            XCTAssertNil(bidResponse)
            XCTAssertEqual(error as NSError?, PBMError.responseDeserializationFailed() as NSError?)
            exp.fulfill()
        }
        waitForExpectations(timeout: 5)
    }

    func testBanner_invalidSize() {
        let adUnitConfig = AdUnitConfig(configId: "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4", size: CGSize(width: -300, height: 250))
        let connection = MockServerConnection()
        let requester = Factory.createBidRequester(connection: connection,
                                                   sdkConfiguration: sdkConfiguration,
                                                   targeting: targeting,
                                                   adUnitConfiguration: adUnitConfig)
        
        let exp = expectation(description: "exp")
        
        requester.requestBids { (bidResponse, error) in
            XCTAssertNil(bidResponse)
            XCTAssertNotNil(error)
            exp.fulfill()
        }
        waitForExpectations(timeout: 5)
    }
    
    func testBanner_invalidAdditionalSize() {
        let adUnitConfig = AdUnitConfig(configId: "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4", size: CGSize(width: 300, height: 250))
        adUnitConfig.additionalSizes = [CGSize(width: -320, height: 50)]
        
        let connection = MockServerConnection()
        let requester = Factory.createBidRequester(connection: connection,
                                                   sdkConfiguration: sdkConfiguration,
                                                   targeting: targeting,
                                                   adUnitConfiguration: adUnitConfig)
        
        let exp = expectation(description: "exp")
        
        requester.requestBids { (bidResponse, error) in
            XCTAssertNil(bidResponse)
            XCTAssertNotNil(error)
            exp.fulfill()
        }
        waitForExpectations(timeout: 5)
    }
    
    func testBanner_requestInProgress() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 300, height: 250))
        let connection = MockServerConnection(onPost: [{ (url, data, timeout, callback) in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                callback(BidResponseTransformer.someValidResponse)
            }
        }])
        let requester = Factory.createBidRequester(connection: connection,
                                                   sdkConfiguration: sdkConfiguration,
                                                   targeting: targeting,
                                                   adUnitConfiguration: adUnitConfig)
        
        let exp_ok = expectation(description: "exp_ok")
        let exp_fail = expectation(description: "exp_fail")
        
        requester.requestBids { (bidResponse, error) in
            exp_ok.fulfill()
            if let error = error {
                XCTFail(error.localizedDescription)
                return
            }
            XCTAssertNotNil(bidResponse)
        }
        
        requester.requestBids { (bidResponse, error) in
            XCTAssertNil(bidResponse)
            XCTAssertNotNil(error)
            exp_fail.fulfill()
        }
        
        waitForExpectations(timeout: 5)
    }

    // MARK: - Host URL lookup failure

    /// When the host URL lookup fails, the requester must not keep the request "in progress".
    /// Original API ad units reuse one requester, so the next `fetchDemand` after the host URL
    /// is set has to reach the server.
    func testHostURLMissing_NextRequestSucceedsOnceHostURLIsSet() {
        Host.shared.reset()
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 300, height: 250))
        let connection = MockServerConnection(onPost: [{ (url, data, timeout, callback) in
            callback(BidResponseTransformer.someValidResponse)
        }])
        let requester = Factory.createBidRequester(connection: connection,
                                                   sdkConfiguration: sdkConfiguration,
                                                   targeting: targeting,
                                                   adUnitConfiguration: adUnitConfig)

        let expNoHost = expectation(description: "exp_no_host")
        requester.requestBids { (bidResponse, error) in
            XCTAssertNil(bidResponse)
            XCTAssertNotNil(error)
            expNoHost.fulfill()
        }
        wait(for: [expNoHost], timeout: 5)

        try! Host.shared.setHostURL(Prebid.devintServerURL, nonTrackingURLString: nil)

        let expWithHost = expectation(description: "exp_with_host")
        requester.requestBids { (bidResponse, error) in
            XCTAssertNil(error, "Expected the request to reach the server, got: \(String(describing: error))")
            XCTAssertNotNil(bidResponse)
            expWithHost.fulfill()
        }
        wait(for: [expWithHost], timeout: 5)
    }

    // MARK: - Request deadline

    func testRequestDeadline_IsTwiceTheTimeoutPlusAMargin() {
        XCTAssertEqual(BidRequesterImpl.requestDeadline(forTimeout: 2), 5, accuracy: 0.0001)
        XCTAssertEqual(BidRequesterImpl.requestDeadline(forTimeout: 0.5), 2, accuracy: 0.0001)
    }

    func testRequestNotAnswered_CompletesAsTimedOutAtTheDeadline() {
        sdkConfiguration.timeoutMillis = 100
        let deadline = BidRequesterImpl.requestDeadline(forTimeout: 0.1)
        // The server never answers, and the network layer never reports a timeout
        let connection = MockServerConnection(onPost: [{ (url, data, timeout, callback) in }])
        let requester = makeRequester(connection: connection)

        let completed = expectation(description: "completed")
        completed.assertForOverFulfill = false
        let completions = CallCounter()
        let start = Date()
        var elapsed: TimeInterval = 0
        var receivedError: Error?
        requester.requestBids { (bidResponse, error) in
            elapsed = Date().timeIntervalSince(start)
            XCTAssertNil(bidResponse)
            receivedError = error
            completions.increment()
            completed.fulfill()
        }

        wait(for: [completed], timeout: deadline + 5)

        XCTAssertEqual(completions.value, 1)
        XCTAssertEqual(PBMError.demandResult(from: receivedError), .prebidDemandTimedOut)
        XCTAssertEqual((receivedError as NSError?)?.domain, NSURLErrorDomain)
        XCTAssertEqual((receivedError as NSError?)?.code, NSURLErrorTimedOut)
        XCTAssertGreaterThanOrEqual(elapsed, deadline - 0.05)
    }

    func testResponseAfterTheDeadline_IsIgnoredAndDoesNotCompleteTheNextRequest() {
        sdkConfiguration.timeoutMillis = 100
        let deadline = BidRequesterImpl.requestDeadline(forTimeout: 0.1)
        var lateCallback: PrebidServerResponseCallback?
        var secondCallback: PrebidServerResponseCallback?
        let secondSent = expectation(description: "second request sent")
        let connection = MockServerConnection(onPost: [
            { (url, data, timeout, callback) in
                lateCallback = callback
            },
            { (url, data, timeout, callback) in
                secondCallback = callback
                secondSent.fulfill()
            }
        ])
        let requester = makeRequester(connection: connection)

        let firstCompleted = expectation(description: "first request completed")
        firstCompleted.assertForOverFulfill = false
        let firstCompletions = CallCounter()
        requester.requestBids { (bidResponse, error) in
            XCTAssertNil(bidResponse)
            XCTAssertEqual(PBMError.demandResult(from: error), .prebidDemandTimedOut)
            firstCompletions.increment()
            firstCompleted.fulfill()
        }
        wait(for: [firstCompleted], timeout: deadline + 5)

        // The timed-out request no longer counts as in progress, so the next one is sent
        let secondCompleted = expectation(description: "second request completed")
        secondCompleted.assertForOverFulfill = false
        let secondCompletions = CallCounter()
        var secondPrice: Float?
        requester.requestBids { (bidResponse, error) in
            XCTAssertNil(error)
            secondPrice = bidResponse?.winningBid?.price
            secondCompletions.increment()
            secondCompleted.fulfill()
        }
        wait(for: [secondSent], timeout: 5)

        // The first request's response arrives while the second request is in flight
        lateCallback?(BidResponseTransformer.makeValidResponse(bidPrice: 0.1))
        secondCallback?(BidResponseTransformer.makeValidResponse(bidPrice: 0.2))
        wait(for: [secondCompleted], timeout: 5)

        XCTAssertEqual(firstCompletions.value, 1)
        XCTAssertEqual(secondCompletions.value, 1)
        XCTAssertEqual(secondPrice, 0.2)
    }

    func testResponseBeforeTheDeadline_CompletesOnce() {
        sdkConfiguration.timeoutMillis = 100
        let deadline = BidRequesterImpl.requestDeadline(forTimeout: 0.1)
        let connection = MockServerConnection(onPost: [{ (url, data, timeout, callback) in
            callback(BidResponseTransformer.someValidResponse)
        }])
        let requester = makeRequester(connection: connection)

        let completed = expectation(description: "completed")
        completed.assertForOverFulfill = false
        let completions = CallCounter()
        requester.requestBids { (bidResponse, error) in
            XCTAssertNotNil(bidResponse)
            XCTAssertNil(error)
            completions.increment()
            completed.fulfill()
        }
        wait(for: [completed], timeout: 5)

        // Keep the requester alive past the deadline
        let pastDeadline = expectation(description: "past the deadline")
        DispatchQueue.main.asyncAfter(deadline: .now() + deadline + 0.3) {
            pastDeadline.fulfill()
        }
        wait(for: [pastDeadline], timeout: deadline + 5)

        XCTAssertEqual(completions.value, 1)
        withExtendedLifetime(requester) {}
    }

    private func makeRequester(connection: PrebidServerConnectionProtocol) -> BidRequester {
        let adUnitConfig = AdUnitConfig(configId: "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4",
                                        size: CGSize(width: 300, height: 250))
        return Factory.createBidRequester(connection: connection,
                                          sdkConfiguration: sdkConfiguration,
                                          targeting: targeting,
                                          adUnitConfiguration: adUnitConfig)
    }

    // MARK: - Regression Tests for Issue #1323

    /// Regression test for GitHub issue #1323: `timeoutMillisDynamic` is a millisecond value
    /// (same unit as `timeoutMillis`), so it must be divided by 1000 before being used as the
    /// `NSTimeInterval` passed to the network layer. Previously it was passed through unconverted,
    /// turning a 500ms timeout into a 500 second one.
    func testTimeoutMillisDynamic_ConvertedFromMillisecondsToSecondsForRequest() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 300, height: 250))

        // Simulates `Prebid.shared.timeoutMillis = 500` (or a previously-stored adaptive timeout).
        sdkConfiguration.timeoutMillisDynamic = NSNumber(value: 500)

        var capturedTimeout: TimeInterval = -1
        let connection = MockServerConnection(onPost: [{ (url, data, timeout, callback) in
            capturedTimeout = timeout
            callback(BidResponseTransformer.someValidResponse)
        }])
        let requester = Factory.createBidRequester(connection: connection,
                                                   sdkConfiguration: sdkConfiguration,
                                                   targeting: targeting,
                                                   adUnitConfiguration: adUnitConfig)

        let exp = expectation(description: "exp")
        requester.requestBids { (_, _) in
            exp.fulfill()
        }

        waitForExpectations(timeout: 5)

        XCTAssertEqual(capturedTimeout, 0.5, accuracy: 0.0001)
    }

    /// Regression test for GitHub issue #1323: the adaptive timeout computed from the bid
    /// response's `tmaxrequest` must be stored back into `timeoutMillisDynamic` in milliseconds,
    /// consistent with every other place that property is read/written. Previously it was stored
    /// as a raw seconds value (e.g. `0.5` instead of `500`).
    func testAdaptiveTimeout_StoredInMillisecondsAfterBidResponse() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 300, height: 250))

        sdkConfiguration.timeoutMillis = 5000
        // `timeoutMillisDynamic` must be nil for the adaptive-timeout branch to run.
        sdkConfiguration.timeoutMillisDynamic = nil

        let connection = MockServerConnection(onPost: [{ (url, data, timeout, callback) in
            callback(BidResponseTransformer.makeValidResponseWithTmax(bidPrice: 0.1, tmaxrequest: 300))
        }])
        let requester = Factory.createBidRequester(connection: connection,
                                                   sdkConfiguration: sdkConfiguration,
                                                   targeting: targeting,
                                                   adUnitConfiguration: adUnitConfig)

        let exp = expectation(description: "exp")
        requester.requestBids { (_, _) in
            exp.fulfill()
        }

        waitForExpectations(timeout: 5)

        guard let dynamicTimeout = sdkConfiguration.timeoutMillisDynamic else {
            XCTFail("Expected an adaptive timeout to be set")
            return
        }

        // With `tmaxrequest` = 300ms, the adaptive timeout should be on the order of hundreds of
        // milliseconds. If it were mistakenly stored in seconds (pre-fix behavior) it would be < 1.
        XCTAssertGreaterThan(dynamicTimeout.doubleValue, 100)
        XCTAssertLessThan(dynamicTimeout.doubleValue, 5000)
    }

    // MARK: - Regression Tests for Issue #1195

    /// Regression test for GitHub issue #1195 crash fix.
    /// Verifies that duplicate network callbacks (from redirects/retries) are handled safely
    /// with @synchronized and nil checking, preventing EXC_BAD_ACCESS at 0x10.
    func testDuplicateCallback_ShouldNotCrash() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 300, height: 250))

        var callbackCount = 0
        let exp = expectation(description: "exp")
        exp.expectedFulfillmentCount = 1 // Should only be called once even with duplicate network callbacks

        // Mock connection that calls the callback TWICE to simulate the race condition
        let connection = MockServerConnection(onPost: [{ (url, data, timeout, callback) in
            NSLog("[TEST] First callback invocation")
            callback(BidResponseTransformer.someValidResponse)

            // Simulate duplicate callback after a small delay (like redirect or retry)
            DispatchQueue.global(qos: .default).asyncAfter(deadline: .now() + 0.1) {
                NSLog("[TEST] Second callback invocation (DUPLICATE - should be handled safely)")
                callback(BidResponseTransformer.someValidResponse)
            }
        }])

        let requester = Factory.createBidRequester(connection: connection,
                                                   sdkConfiguration: sdkConfiguration,
                                                   targeting: targeting,
                                                   adUnitConfiguration: adUnitConfig)

        requester.requestBids { (bidResponse, error) in
            callbackCount += 1
            NSLog("[TEST] Completion block called (count: \(callbackCount))")

            if callbackCount == 1 {
                // First call should succeed
                XCTAssertNotNil(bidResponse)
                XCTAssertNil(error)
                exp.fulfill()
            } else {
                // Second call should never happen with proper fix
                XCTFail("Completion block called \(callbackCount) times - should only be called once!")
            }
        }

        waitForExpectations(timeout: 2)

        // Give time for the duplicate callback to potentially execute
        Thread.sleep(forTimeInterval: 0.5)

        // Verify completion was only called once
        XCTAssertEqual(callbackCount, 1, "Completion should be called exactly once, but was called \(callbackCount) times")
    }

    /// Regression test for GitHub issue #1195 with concurrent callbacks.
    /// Verifies thread-safe handling when multiple threads invoke callbacks simultaneously.
    func testConcurrentDuplicateCallbacks_ShouldBeThreadSafe() {
        let configId = "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4"
        let adUnitConfig = AdUnitConfig(configId: configId, size: CGSize(width: 300, height: 250))

        var callbackCount = 0
        let callbackLock = NSLock()
        let exp = expectation(description: "exp")
        exp.expectedFulfillmentCount = 1

        // Mock connection that calls callback from multiple threads simultaneously
        let connection = MockServerConnection(onPost: [{ (url, data, timeout, callback) in
            let response = BidResponseTransformer.someValidResponse

            // Call from multiple threads at nearly the same time
            DispatchQueue.global(qos: .userInitiated).async {
                NSLog("[TEST] Thread 1 callback")
                callback(response)
            }

            DispatchQueue.global(qos: .background).async {
                NSLog("[TEST] Thread 2 callback (concurrent duplicate)")
                callback(response)
            }

            DispatchQueue.global(qos: .utility).async {
                NSLog("[TEST] Thread 3 callback (concurrent duplicate)")
                callback(response)
            }
        }])

        let requester = Factory.createBidRequester(connection: connection,
                                                   sdkConfiguration: sdkConfiguration,
                                                   targeting: targeting,
                                                   adUnitConfiguration: adUnitConfig)

        requester.requestBids { (bidResponse, error) in
            callbackLock.lock()
            callbackCount += 1
            let currentCount = callbackCount
            callbackLock.unlock()

            NSLog("[TEST] Completion block called (count: \(currentCount))")

            if currentCount == 1 {
                XCTAssertNotNil(bidResponse)
                XCTAssertNil(error)
                exp.fulfill()
            } else {
                XCTFail("Completion called \(currentCount) times - should only be called once!")
            }
        }

        waitForExpectations(timeout: 2)

        // Give time for concurrent callbacks to potentially execute
        Thread.sleep(forTimeInterval: 0.5)

        callbackLock.lock()
        let finalCount = callbackCount
        callbackLock.unlock()

        XCTAssertEqual(finalCount, 1, "Completion should be called exactly once even with concurrent callbacks, but was called \(finalCount) times")
    }

    // MARK: - Bids without a size

    private func winningBidSize(
        size: CGSize = CGSize(width: 300, height: 250),
        bidType: String = "banner",
        sizeFragment: String = "",
        configure: (AdUnitConfig) -> Void = { _ in }
    ) -> CGSize? {
        let adUnitConfig = AdUnitConfig(configId: "b6260e2b-bc4c-4d10-bdb5-f7bdd62f5ed4", size: size)
        configure(adUnitConfig)
        let validResponse = BidResponseTransformer.makeValidResponse(bidPrice: 0.1, bidType: bidType)
        let body = String(decoding: validResponse.rawData ?? Data(), as: UTF8.self)
            .replacingOccurrences(of: "\"w\":300,\"h\":250,", with: sizeFragment)
        let connection = MockServerConnection(onPost: [{ (_, _, _, callback) in
            callback(BidResponseTransformer.buildResponse(body))
        }])
        let requester = Factory.createBidRequester(connection: connection,
                                                   sdkConfiguration: sdkConfiguration,
                                                   targeting: targeting,
                                                   adUnitConfiguration: adUnitConfig)
        var bidSize: CGSize?
        let exp = expectation(description: "bid response")
        requester.requestBids { bidResponse, _ in
            bidSize = bidResponse?.winningBid?.size
            exp.fulfill()
        }
        waitForExpectations(timeout: 5)
        return bidSize
    }

    func testBannerBidWithoutSize_UsesTheAdUnitSize() {
        XCTAssertEqual(winningBidSize(), CGSize(width: 300, height: 250))
        XCTAssertEqual(winningBidSize(sizeFragment: "\"w\":0,\"h\":0,"), CGSize(width: 300, height: 250))
    }

    func testBannerBidWithSize_KeepsItsSize() {
        XCTAssertEqual(winningBidSize(sizeFragment: "\"w\":320,\"h\":50,"), CGSize(width: 320, height: 50))
    }

    func testBidWithoutSize_IsUnchangedOutsideRenderedBanners() {
        XCTAssertEqual(winningBidSize(bidType: "video"), .zero)
        XCTAssertEqual(winningBidSize { $0.adConfiguration.isInterstitialAd = true }, .zero)
        XCTAssertEqual(winningBidSize { $0.adConfiguration.isOriginalAPI = true }, .zero)
    }
}

/// Counts completion calls, which can arrive on any thread.
private final class CallCounter {
    private let lock = NSLock()
    private var count = 0

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    func increment() {
        lock.lock()
        defer { lock.unlock() }
        count += 1
    }
}
