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

import XCTest
import CoreFoundation

@_spi(PBMInternal) @testable import PrebidMobile

class PBMVastLoaderCheckForAds : XCTestCase {
    
    let sdkConfiguration = Prebid.mock
    
    var wrapper1:VastWrapperAd! = nil
    var wrapper2:VastWrapperAd! = nil
    var inline:VastInlineAd! = nil
    
    var response1:VastResponse!
    var response2:VastResponse!
    var response3:VastResponse!
    
    var vastAdsBuilder:VastAdsBuilder?
    
    var expectationResponse1ErrorURICalled:XCTestExpectation!
    var expectationResponse2ErrorURICalled:XCTestExpectation!
    var expectationResponse3ErrorURICalled:XCTestExpectation!

    // The URL each no-ad rule received, as it was requested.
    var firedURL1: String?
    var firedURL2: String?
    
    override func setUp() {
        
        let connection = UtilitiesForTesting.createConnectionForMockedTest()
        self.vastAdsBuilder = VastAdsBuilder(connection: connection)
        
        wrapper1 = VastWrapperAd()
        wrapper2 = VastWrapperAd()
        inline = VastInlineAd()
        
        response1 = VastResponse()
        response2 = VastResponse()
        response3 = VastResponse()
        
        response1.noAdsResponseURIs = ["http://response1/noAds"]
        response2.noAdsResponseURIs = ["http://response2/noAds"]
        response3.noAdsResponseURIs = ["http://response3/noAds"]
        
        MockServer.shared.reset()
        let rule1 =  MockServerRule(fireAndForgetURLNeedle: "http://response1/noAds", connectionID: connection.internalID)
        rule1.mockServerReceivedRequestHandler = { (urlRequest:URLRequest) in
            self.firedURL1 = urlRequest.url?.absoluteString
            self.fulfillOrFail(self.expectationResponse1ErrorURICalled, "expectationResponse1ErrorURICalled")
        }
        
        let rule2 = MockServerRule(fireAndForgetURLNeedle: "http://response2/noAds", connectionID: connection.internalID)
        rule2.mockServerReceivedRequestHandler = { (urlRequest:URLRequest) in
            self.firedURL2 = urlRequest.url?.absoluteString
            self.fulfillOrFail(self.expectationResponse2ErrorURICalled, "expectationResponse2ErrorURICalled")
        }
        
        let rule3 = MockServerRule(fireAndForgetURLNeedle: "http://response3/noAds", connectionID: connection.internalID)
        rule3.mockServerReceivedRequestHandler = { (urlRequest:URLRequest) in
            self.fulfillOrFail(self.expectationResponse3ErrorURICalled, "expectationResponse3ErrorURICalled")
        }
        
        MockServer.shared.resetRules([rule1, rule2, rule3])
    }
    
    override func tearDown() {
        self.vastAdsBuilder = nil
        self.expectationResponse1ErrorURICalled = nil
        self.expectationResponse2ErrorURICalled = nil
        self.expectationResponse3ErrorURICalled = nil
        MockServer.shared.reset()
    }
    
    
    //A single response with an ad, whether it's an inline or wrapper should pass and not fire NoAds URIs.
    func testPositiveSingleInlineOrWrapper() {
        response1.vastAbstractAds = [inline!]
        XCTAssert(vastAdsBuilder?.checkHasNoAdsAndFireURIs(vastResponse: response1) == false)
        
        response1.vastAbstractAds = [wrapper1!]
        XCTAssert(vastAdsBuilder?.checkHasNoAdsAndFireURIs(vastResponse: response1) == false)
    }
    
    //A response with no ads should fire the response's noAdsURI.
    func testNegativeSingleNoAds() {
        self.expectationResponse1ErrorURICalled = self.expectation(description: "expectationResponse1ErrorURICalled")
        
        XCTAssert(vastAdsBuilder?.checkHasNoAdsAndFireURIs(vastResponse: response1) == true)
        
        self.waitForExpectations(timeout: 1.0, handler:nil)
    }
    
    func testPositiveTwoResponses() {
        response1.vastAbstractAds = [wrapper1!]
        wrapper1.vastResponse = response2
        response2.parentWrapper = wrapper1
        
        response2.vastAbstractAds = [inline!]
        
        XCTAssert(vastAdsBuilder?.checkHasNoAdsAndFireURIs(vastResponse: response1) == false)
    }
    
    //A response with a nextResponse but no ads should fire that response's noAdsURI.
    func testNegativeTwoResponsesNoAdsOnSecond() {
        self.expectationResponse1ErrorURICalled = self.expectation(description: "expectationResponse1ErrorURICalled")
        self.expectationResponse2ErrorURICalled = self.expectation(description: "expectationResponse2ErrorURICalled")
        
        response1.vastAbstractAds = [wrapper1!]
        wrapper1.vastResponse = response2
        
        //No Ads on response2
        response2.parentWrapper = wrapper1
        
        XCTAssert(vastAdsBuilder?.checkHasNoAdsAndFireURIs(vastResponse: response1) == true)
        
        self.waitForExpectations(timeout: 1.0, handler:nil)
    }
    
    func testPositiveThreeResponses() {
        
        response1.vastAbstractAds = [wrapper1!]
        wrapper1.vastResponse = response2
        
        response2.parentWrapper = wrapper1
        response2.vastAbstractAds = [wrapper2!]
        wrapper2.vastResponse = response3
        
        response3.parentWrapper = wrapper2
        response3.vastAbstractAds = [inline!]
        
        XCTAssert(vastAdsBuilder?.checkHasNoAdsAndFireURIs(vastResponse: response1) == false)
    }
    
    func testNegativeThreeResponsesNoAdsOnLast() {
        
        self.expectationResponse1ErrorURICalled = self.expectation(description: "expectationResponse1ErrorURICalled")
        self.expectationResponse2ErrorURICalled = self.expectation(description: "expectationResponse2ErrorURICalled")
        self.expectationResponse3ErrorURICalled = self.expectation(description: "expectationResponse3ErrorURICalled")
        
        response1.vastAbstractAds = [wrapper1!]
        wrapper1.vastResponse = response2
        
        response2.parentWrapper = wrapper1
        response2.vastAbstractAds = [wrapper2!]
        wrapper2.vastResponse = response3
        
        //No ads on response3
        response3.parentWrapper = wrapper2
        
        XCTAssert(vastAdsBuilder?.checkHasNoAdsAndFireURIs(vastResponse: response1) == true)
        self.waitForExpectations(timeout: 1.0, handler:nil)
    }

    // A no-ad response parsed from XML should fire its VAST-level Error URI.
    func testNegativeNoAdsParsedFromXML() {
        let xml = """
        <VAST version="3.0">
            <Error><![CDATA[http://response1/noAds]]></Error>
        </VAST>
        """
        guard let response = VastParser().parseAdsResponse(Data(xml.utf8)) else {
            XCTFail("Could not parse the no-ad response")
            return
        }

        expectationResponse1ErrorURICalled = expectation(description: "expectationResponse1ErrorURICalled")

        XCTAssert(vastAdsBuilder?.checkHasNoAdsAndFireURIs(vastResponse: response) == true)

        waitForExpectations(timeout: 1.0, handler: nil)
    }

    // The [ERRORCODE] macro in the Error URI of a no-ad response is replaced with 303 before the request.
    // Left in place, its brackets keep the URI from becoming a URL on iOS 17 and later.
    func testNegativeNoAdsErrorCodeMacroParsedFromXML() {
        let xml = """
        <VAST version="3.0">
            <Error><![CDATA[http://response1/noAds?code=[ERRORCODE]]]></Error>
        </VAST>
        """
        guard let response = VastParser().parseAdsResponse(Data(xml.utf8)) else {
            XCTFail("Could not parse the no-ad response")
            return
        }

        expectationResponse1ErrorURICalled = expectation(description: "expectationResponse1ErrorURICalled")

        XCTAssert(vastAdsBuilder?.checkHasNoAdsAndFireURIs(vastResponse: response) == true)

        waitForExpectations(timeout: 1.0, handler: nil)
        XCTAssertEqual(firedURL1, "http://response1/noAds?code=303")
    }

    // Every Error URI up the wrapper chain gets 303, including the percent-encoded form of the macro.
    func testNegativeTwoResponsesNoAdsOnSecondErrorCodeMacro() {
        expectationResponse1ErrorURICalled = expectation(description: "expectationResponse1ErrorURICalled")
        expectationResponse2ErrorURICalled = expectation(description: "expectationResponse2ErrorURICalled")

        response1.noAdsResponseURIs = ["http://response1/noAds?code=[ERRORCODE]"]
        response2.noAdsResponseURIs = ["http://response2/noAds?code=%5bERRORCODE%5d&again=[ERRORCODE]"]

        response1.vastAbstractAds = [wrapper1!]
        wrapper1.vastResponse = response2

        // No ads on response2
        response2.parentWrapper = wrapper1

        XCTAssert(vastAdsBuilder?.checkHasNoAdsAndFireURIs(vastResponse: response1) == true)

        waitForExpectations(timeout: 1.0, handler: nil)
        XCTAssertEqual(firedURL1, "http://response1/noAds?code=303")
        XCTAssertEqual(firedURL2, "http://response2/noAds?code=303&again=303")
    }

    // An Error URI without the macro is requested unchanged.
    func testNegativeSingleNoAdsWithoutErrorCodeMacro() {
        expectationResponse1ErrorURICalled = expectation(description: "expectationResponse1ErrorURICalled")

        response1.noAdsResponseURIs = ["http://response1/noAds?code=900&cb=12345"]

        XCTAssert(vastAdsBuilder?.checkHasNoAdsAndFireURIs(vastResponse: response1) == true)

        waitForExpectations(timeout: 1.0, handler: nil)
        XCTAssertEqual(firedURL1, "http://response1/noAds?code=900&cb=12345")
    }

    func testNoAdsAfterNestedWrappersRequestsEveryWrapperError() {
        let first = wrapperVast("http://wrapper/one", errors: [
            "http://error/one?code=[ERRORCODE]", "http://error/two?code=%5berrorcode%5d", "  "
        ])
        let second = wrapperVast("http://wrapper/two", errors: ["http://error/three?code=[ERRORCODE]"])
        let empty = "<VAST version=\"4.3\"><Error><![CDATA[http://error/empty?code=[ERRORCODE]]]></Error></VAST>"

        assertWrapperRequests(rootXML: first, responses: ["http://wrapper/one": second, "http://wrapper/two": empty],
                              expectedErrorURLs: ["http://error/one?code=303", "http://error/two?code=303",
                                                  "http://error/three?code=303", "http://error/empty?code=303"])
    }

    func testNoAdsWithoutRootErrorStillRequestsWrapperError() {
        assertWrapperRequests(rootXML: wrapperVast("http://wrapper/one", errors: ["http://error/one?code=[ERRORCODE]"]),
                              responses: ["http://wrapper/one": "<VAST version=\"4.3\"/>"],
                              expectedErrorURLs: ["http://error/one?code=303"])
    }

    func testBlankResponseErrorDoesNotSendRequest() throws {
        let xml = "<VAST version=\"4.3\"><Error>   </Error></VAST>"
        let response = try XCTUnwrap(VastParser().parseAdsResponse(Data(xml.utf8)))
        let builder = VastAdsBuilder(connection: MockServerConnection())

        XCTAssertTrue(builder.checkHasNoAdsAndFireURIs(vastResponse: response))
    }

    func testSuccessfulWrapperDoesNotRequestNoAdErrors() throws {
        let inlineData = try XCTUnwrap(UtilitiesForTesting.loadFileAsDataFromBundle("document_with_one_inline_ad.xml"))
        assertWrapperRequests(rootXML: wrapperVast("http://wrapper/one", errors: ["http://error/one?code=[ERRORCODE]"]),
                              responses: ["http://wrapper/one": String(decoding: inlineData, as: UTF8.self)],
                              expectedErrorURLs: [], expectNoAds: false)
    }

    func testNoAdsDoesNotRequestSuccessfulSiblingWrapperError() throws {
        let inlineData = try XCTUnwrap(UtilitiesForTesting.loadFileAsDataFromBundle("document_with_one_inline_ad.xml"))
        let root = "<VAST version=\"4.3\">"
            + wrapperAdXML("http://wrapper/empty", errors: ["http://error/empty?code=[ERRORCODE]"])
            + wrapperAdXML("http://wrapper/filled", errors: ["http://error/filled?code=[ERRORCODE]"])
            + "</VAST>"
        assertWrapperRequests(rootXML: root,
                              responses: ["http://wrapper/empty": "<VAST version=\"4.3\"/>",
                                          "http://wrapper/filled": String(decoding: inlineData, as: UTF8.self)],
                              expectedErrorURLs: ["http://error/empty?code=303"])
    }

    func testNoAdsReportsBothEmptySiblingBranches() {
        let root = "<VAST version=\"4.3\">"
            + wrapperAdXML("http://wrapper/one", errors: ["http://error/one?code=[ERRORCODE]"])
            + wrapperAdXML("http://wrapper/two", errors: ["http://error/two?code=[ERRORCODE]"])
            + "</VAST>"
        assertWrapperRequests(rootXML: root,
                              responses: ["http://wrapper/one": "<VAST version=\"4.3\"/>",
                                          "http://wrapper/two": "<VAST version=\"4.3\"/>"],
                              expectedErrorURLs: ["http://error/one?code=303", "http://error/two?code=303"])
    }

    func testNoAdsReportsSharedWrapperErrorsOncePerLoad() {
        let root = "<VAST version=\"4.3\">"
            + wrapperAdXML("http://wrapper/shared", errors: [
                "http://error/shared-one?code=[ERRORCODE]", "http://error/shared-two?code=[ERRORCODE]"
            ], allowMultipleAds: true)
            + "</VAST>"
        let branches = "<VAST version=\"4.3\">"
            + wrapperAdXML("http://wrapper/one", errors: ["http://error/one?code=[ERRORCODE]"])
            + wrapperAdXML("http://wrapper/two", errors: ["http://error/two?code=[ERRORCODE]"])
            + "</VAST>"
        let empty = "<VAST version=\"4.3\"/>"
        assertExactErrorRequests(rootXML: root,
                                 responses: ["http://wrapper/shared": branches,
                                             "http://wrapper/one": empty, "http://wrapper/two": empty],
                                 expectedErrorURLs: ["http://error/one?code=303", "http://error/two?code=303",
                                                     "http://error/shared-one?code=303",
                                                     "http://error/shared-two?code=303"])
    }

    // VAST 4.3 does not allow a response-level Error next to Ad elements, but the parser accepts it.
    func testNoAdsReportsRootErrorOncePerLoad() {
        let root = "<VAST version=\"4.3\"><Error><![CDATA[http://error/root?code=[ERRORCODE]]]></Error>"
            + wrapperAdXML("http://wrapper/one", errors: ["http://error/one?code=[ERRORCODE]"])
            + wrapperAdXML("http://wrapper/two", errors: ["http://error/two?code=[ERRORCODE]"])
            + "</VAST>"
        let empty = "<VAST version=\"4.3\"/>"
        assertExactErrorRequests(rootXML: root,
                                 responses: ["http://wrapper/one": empty, "http://wrapper/two": empty],
                                 expectedErrorURLs: ["http://error/root?code=303", "http://error/one?code=303",
                                                     "http://error/two?code=303"])
    }

    // One sibling fails while the other is still loading: the load completes once, with the failure.
    func testFailedSiblingCompletesLoadOnceWithError() throws {
        let inlineData = try XCTUnwrap(UtilitiesForTesting.loadFileAsDataFromBundle("document_with_one_inline_ad.xml"))
        let root = "<VAST version=\"4.3\">"
            + wrapperAdXML("http://wrapper/failed", errors: ["http://error/failed?code=[ERRORCODE]"])
            + wrapperAdXML("http://wrapper/late", errors: ["http://error/late?code=[ERRORCODE]"])
            + "</VAST>"
        var lateCompletion: PrebidServerResponseCallback?
        let respond: MockServerConnection.GetHandler = { url, _, completion in
            switch url {
            case "http://wrapper/failed":
                DispatchQueue.main.async { completion(Self.serverResponse(statusCode: 404)) }
            case "http://wrapper/late":
                lateCompletion = completion
            default:
                XCTFail("Unexpected wrapper request: \(url)")
            }
        }
        // No fire-and-forget handlers: the connection fails the test if a failed load requests an Error URL.
        let connection = MockServerConnection(onGet: [respond, respond])
        var results: [(ads: [VastAbstractAd]?, error: Error?)] = []
        let failed = expectation(description: "VAST load failed")
        vastAdsBuilder = VastAdsBuilder(connection: connection)
        vastAdsBuilder?.buildAds(Data(root.utf8)) { ads, error in
            results.append((ads, error))
            if results.count == 1 {
                failed.fulfill()
            }
        }
        wait(for: [failed], timeout: 3)

        // The late sibling's response arrives after the load has already failed.
        let respondLate = try XCTUnwrap(lateCompletion)
        respondLate(Self.serverResponse(statusCode: 200, data: inlineData))

        XCTAssertEqual(results.count, 1)
        XCTAssertNil(results.first?.ads)
        XCTAssertEqual((results.first?.error as NSError?)?.code, 404)
    }

    // VAST 4.3 allows several `<VAST>`-level `<Error>` elements; a no-ad response requests each one.
    func testNoAdsRequestsEveryRootError() {
        let root = "<VAST version=\"4.3\">"
            + "<Error><![CDATA[http://adserver-a/noad?code=[ERRORCODE]]]></Error>"
            + "<Error><![CDATA[http://adserver-b/noad?code=[ERRORCODE]]]></Error>"
            + "</VAST>"
        assertExactErrorRequests(rootXML: root, responses: [:],
                                 expectedErrorURLs: ["http://adserver-a/noad?code=303",
                                                     "http://adserver-b/noad?code=303"])
    }

    // VAST 4.3, section 3.19: a Wrapper with fallbackOnNoAd="true" that leads to no ads leaves the other ads
    // of its response to play. The empty branch still reports 303; the response that falls back does not.
    func testFallbackOnNoAdLoadsTheOtherAd() throws {
        let root = "<VAST version=\"4.3\"><Error><![CDATA[http://error/root?code=[ERRORCODE]]]></Error>"
            + wrapperAdXML("http://wrapper/empty", errors: ["http://error/fallback?code=[ERRORCODE]"],
                           fallbackOnNoAd: true)
            + (try inlineAdXML())
            + "</VAST>"
        let empty = "<VAST version=\"4.3\"><Error><![CDATA[http://error/empty?code=[ERRORCODE]]]></Error></VAST>"
        assertExactErrorRequests(rootXML: root, responses: ["http://wrapper/empty": empty],
                                 expectedErrorURLs: ["http://error/empty?code=303", "http://error/fallback?code=303"],
                                 expectedError: nil)
    }

    // Below a Wrapper without allowMultipleAds="true", a response keeps one ad. The InLine ad next to a Wrapper
    // with fallbackOnNoAd="true" is kept aside, and plays when that Wrapper leads to no ads.
    func testFallbackOnNoAdBelowWrapperLoadsTheInLineAd() throws {
        let root = "<VAST version=\"4.3\"><Error><![CDATA[http://error/root?code=[ERRORCODE]]]></Error>"
            + wrapperAdXML("http://wrapper/second", errors: ["http://error/second?code=[ERRORCODE]"])
            + "</VAST>"
        let second = "<VAST version=\"4.3\">"
            + wrapperAdXML("http://wrapper/empty", errors: ["http://error/fallback?code=[ERRORCODE]"],
                           fallbackOnNoAd: true)
            + (try inlineAdXML())
            + "</VAST>"
        let empty = "<VAST version=\"4.3\"><Error><![CDATA[http://error/empty?code=[ERRORCODE]]]></Error></VAST>"
        assertExactErrorRequests(rootXML: root,
                                 responses: ["http://wrapper/second": second, "http://wrapper/empty": empty],
                                 expectedErrorURLs: ["http://error/empty?code=303", "http://error/fallback?code=303"],
                                 expectedError: nil)
    }

    // When that Wrapper leads to an ad, the InLine ad kept aside is not added, so the response still keeps one ad.
    func testFallbackOnNoAdBelowWrapperKeepsOneAdWhenTheWrapperLoads() throws {
        let root = "<VAST version=\"4.3\">" + wrapperAdXML("http://wrapper/second", errors: []) + "</VAST>"
        let second = "<VAST version=\"4.3\">"
            + wrapperAdXML("http://wrapper/inline", errors: ["http://error/fallback?code=[ERRORCODE]"],
                           fallbackOnNoAd: true)
            + (try inlineAdXML())
            + "</VAST>"
        let inline = "<VAST version=\"4.3\">" + (try inlineAdXML()) + "</VAST>"
        assertExactErrorRequests(rootXML: root,
                                 responses: ["http://wrapper/second": second, "http://wrapper/inline": inline],
                                 expectedErrorURLs: [], expectedError: nil)
    }

    // VAST 4.3, section 3.19: below a Wrapper with followAdditionalWrappers="false", Wrappers are ignored.
    // The response is limited to one ad, and that ad is its InLine ad, not the ignored Wrapper before it.
    func testIgnoredWrapperLeavesTheInLineAd() throws {
        let root = "<VAST version=\"4.3\"><Error><![CDATA[http://error/root?code=[ERRORCODE]]]></Error>"
            + wrapperAdXML("http://wrapper/second", errors: ["http://error/second?code=[ERRORCODE]"],
                           followAdditionalWrappers: false)
            + "</VAST>"
        let second = "<VAST version=\"4.3\">"
            + wrapperAdXML("http://wrapper/ignored", errors: ["http://error/ignored?code=[ERRORCODE]"])
            + (try inlineAdXML())
            + "</VAST>"
        assertExactErrorRequests(rootXML: root, responses: ["http://wrapper/second": second],
                                 expectedErrorURLs: [], expectedError: nil)
    }

    func testNoAdWithoutFallbackOnNoAdFailsTheLoad() throws {
        let root = "<VAST version=\"4.3\"><Error><![CDATA[http://error/root?code=[ERRORCODE]]]></Error>"
            + wrapperAdXML("http://wrapper/empty", errors: ["http://error/wrapper?code=[ERRORCODE]"])
            + (try inlineAdXML())
            + "</VAST>"
        assertExactErrorRequests(rootXML: root, responses: ["http://wrapper/empty": "<VAST version=\"4.3\"/>"],
                                 expectedErrorURLs: ["http://error/wrapper?code=303", "http://error/root?code=303"])
    }

    // With no other ad to fall back on, the load fails and the report goes on up the chain.
    func testFallbackOnNoAdWithoutAnotherAdFailsTheLoad() {
        let root = "<VAST version=\"4.3\"><Error><![CDATA[http://error/root?code=[ERRORCODE]]]></Error>"
            + wrapperAdXML("http://wrapper/empty", errors: ["http://error/fallback?code=[ERRORCODE]"],
                           fallbackOnNoAd: true)
            + "</VAST>"
        assertExactErrorRequests(rootXML: root, responses: ["http://wrapper/empty": "<VAST version=\"4.3\"/>"],
                                 expectedErrorURLs: ["http://error/fallback?code=303", "http://error/root?code=303"])
    }

    // A Wrapper's VASTAdTagURI answered with HTTP 204 (No Content) leads to a response without ads,
    // as `<VAST/>` does: the Wrapper and the response above it get 303.
    func testNoContentAnswerIsAResponseWithoutAds() {
        let root = "<VAST version=\"4.3\"><Error><![CDATA[http://error/root?code=[ERRORCODE]]]></Error>"
            + wrapperAdXML("http://wrapper/empty", errors: ["http://error/wrapper?code=[ERRORCODE]"])
            + "</VAST>"
        assertExactErrorRequests(rootXML: root, responses: [:], statusCodes: ["http://wrapper/empty": 204],
                                 expectedErrorURLs: ["http://error/wrapper?code=303", "http://error/root?code=303"])
    }

    func testFallbackOnNoAdAfterNoContentAnswerLoadsTheOtherAd() throws {
        let root = "<VAST version=\"4.3\"><Error><![CDATA[http://error/root?code=[ERRORCODE]]]></Error>"
            + wrapperAdXML("http://wrapper/empty", errors: ["http://error/fallback?code=[ERRORCODE]"],
                           fallbackOnNoAd: true)
            + (try inlineAdXML())
            + "</VAST>"
        assertExactErrorRequests(rootXML: root, responses: [:], statusCodes: ["http://wrapper/empty": 204],
                                 expectedErrorURLs: ["http://error/fallback?code=303"], expectedError: nil)
    }

    func testFallbackOnNoAdBelowWrapperAfterNoContentAnswerLoadsTheInLineAd() throws {
        let root = "<VAST version=\"4.3\"><Error><![CDATA[http://error/root?code=[ERRORCODE]]]></Error>"
            + wrapperAdXML("http://wrapper/second", errors: ["http://error/second?code=[ERRORCODE]"])
            + "</VAST>"
        let second = "<VAST version=\"4.3\">"
            + wrapperAdXML("http://wrapper/empty", errors: ["http://error/fallback?code=[ERRORCODE]"],
                           fallbackOnNoAd: true)
            + (try inlineAdXML())
            + "</VAST>"
        assertExactErrorRequests(rootXML: root, responses: ["http://wrapper/second": second],
                                 statusCodes: ["http://wrapper/empty": 204],
                                 expectedErrorURLs: ["http://error/fallback?code=303"], expectedError: nil)
    }

    // Any other status code is a failed request, not a response without ads: the load fails,
    // with no fallback and no Error URI requested.
    func testServerErrorAnswerFailsTheLoadWithoutErrorRequests() throws {
        let root = "<VAST version=\"4.3\"><Error><![CDATA[http://error/root?code=[ERRORCODE]]]></Error>"
            + wrapperAdXML("http://wrapper/failed", errors: ["http://error/fallback?code=[ERRORCODE]"],
                           fallbackOnNoAd: true)
            + (try inlineAdXML())
            + "</VAST>"
        assertExactErrorRequests(rootXML: root, responses: [:], statusCodes: ["http://wrapper/failed": 500],
                                 expectedErrorURLs: [], expectedError: "Server responded with status code 500")
    }

    // VAST 4.3, section 2.3.5.1: past the Wrapper limit, every Wrapper in the chain gets 302.
    // A `<VAST>`-level Error is for no-ad responses, so the root's is not requested.
    func testWrapperLimitRequestsEveryWrapperErrorWith302() {
        let root = "<VAST version=\"4.3\"><Error><![CDATA[http://error/root?code=[ERRORCODE]]]></Error>"
            + wrapperAdXML(wrapperURL("a", 1), errors: [wrapperErrorURL("a", 1)])
            + "</VAST>"
        assertExactErrorRequests(rootXML: root, responses: wrapperChain("a", from: 1, to: 6),
                                 expectedErrorURLs: (1...6).map { wrapperErrorURL("a", $0, code: "302") },
                                 expectedError: "Wrapper limit reached")
    }

    // Two chains past the limit below one shared Wrapper: the shared Wrapper gets 302 once.
    func testWrapperLimitReportsSharedWrapperOnce() {
        let root = "<VAST version=\"4.3\">"
            + wrapperAdXML(wrapperURL("shared", 1), errors: [wrapperErrorURL("shared", 1)], allowMultipleAds: true)
            + "</VAST>"
        let branches = "<VAST version=\"4.3\">"
            + wrapperAdXML(wrapperURL("a", 2), errors: [wrapperErrorURL("a", 2)])
            + wrapperAdXML(wrapperURL("b", 2), errors: [wrapperErrorURL("b", 2)])
            + "</VAST>"
        let responses = [wrapperURL("shared", 1): branches]
            .merging(wrapperChain("a", from: 2, to: 6)) { first, _ in first }
            .merging(wrapperChain("b", from: 2, to: 6)) { first, _ in first }
        let expectedURLs = [wrapperErrorURL("shared", 1, code: "302")]
            + (2...6).map { wrapperErrorURL("a", $0, code: "302") }
            + (2...6).map { wrapperErrorURL("b", $0, code: "302") }
        assertExactErrorRequests(rootXML: root, responses: responses, expectedErrorURLs: expectedURLs,
                                 expectedError: "Wrapper limit reached", respondInline: true)
    }

    // A 204 answer past the limit is a Wrapper response like any other: the chain gets 302, not 303.
    func testNoContentAnswerPastWrapperLimitRequestsEveryWrapperErrorWith302() {
        let root = "<VAST version=\"4.3\"><Error><![CDATA[http://error/root?code=[ERRORCODE]]]></Error>"
            + wrapperAdXML(wrapperURL("a", 1), errors: [wrapperErrorURL("a", 1)])
            + "</VAST>"
        var responses = wrapperChain("a", from: 1, to: 6)
        responses[wrapperURL("a", 6)] = nil
        assertExactErrorRequests(rootXML: root, responses: responses, statusCodes: [wrapperURL("a", 6): 204],
                                 expectedErrorURLs: (1...6).map { wrapperErrorURL("a", $0, code: "302") },
                                 expectedError: "Wrapper limit reached")
    }

    private func wrapperVast(_ url: String, errors: [String]) -> String {
        "<VAST version=\"4.3\">" + wrapperAdXML(url, errors: errors) + "</VAST>"
    }

    private func wrapperAdXML(_ url: String, errors: [String], allowMultipleAds: Bool = false,
                              fallbackOnNoAd: Bool? = nil, followAdditionalWrappers: Bool? = nil) -> String {
        let errorXML = errors.map { "<Error><![CDATA[\($0)]]></Error>" }.joined()
        let fallbackAttribute = fallbackOnNoAd.map { " fallbackOnNoAd=\"\($0)\"" } ?? ""
        let followAttribute = followAdditionalWrappers.map { " followAdditionalWrappers=\"\($0)\"" } ?? ""
        return "<Ad id=\"1\"><Wrapper allowMultipleAds=\"\(allowMultipleAds)\"\(fallbackAttribute)\(followAttribute)>"
            + "<AdSystem>test</AdSystem>" + errorXML
            + "<VASTAdTagURI><![CDATA[\(url)]]></VASTAdTagURI></Wrapper></Ad>"
    }

    private func assertWrapperRequests(rootXML: String, responses: [String: String],
                                       expectedErrorURLs: [String], expectNoAds: Bool = true) {
        let connection = UtilitiesForTesting.createConnectionForMockedTest()
        vastAdsBuilder = VastAdsBuilder(connection: connection)
        var rules = responses.map { url, xml in
            MockServerRule(urlNeedle: url, mimeType: MockServerMimeType.XML.rawValue,
                           connectionID: connection.internalID, strResponse: xml)
        }
        for expectedURL in expectedErrorURLs {
            let called = expectation(description: expectedURL)
            let rule = MockServerRule(fireAndForgetURLNeedle: expectedURL, connectionID: connection.internalID)
            rule.mockServerReceivedRequestHandler = { request in
                XCTAssertEqual(request.url?.absoluteString, expectedURL)
                called.fulfill()
            }
            rules.append(rule)
        }
        MockServer.shared.resetRules(rules)
        MockServer.shared.notFoundRule.mockServerReceivedRequestHandler = { request in
            XCTFail("Unexpected request: \(request)")
        }
        let completed = expectation(description: "VAST load completed")
        vastAdsBuilder?.buildAds(Data(rootXML.utf8)) { ads, error in
            if expectNoAds {
                XCTAssertNil(ads)
                XCTAssertEqual(error?.localizedDescription, "One or more responses had no ads")
            } else {
                XCTAssertNil(error)
                XCTAssertEqual(ads?.count, 1)
            }
            completed.fulfill()
        }
        waitForExpectations(timeout: 3)
    }

    // Unlike MockServer rules, the connection fails the test on any request beyond `expectedErrorURLs`,
    // so an Error URL requested twice is caught. A nil `expectedError` expects one ad.
    // `statusCodes` answers those wrapper requests with that status code and an empty body, as URLSession does.
    // `respondInline` answers each wrapper request before `get` returns, so every branch finishes
    // before the load's completion is checked.
    private func assertExactErrorRequests(rootXML: String, responses: [String: String],
                                          statusCodes: [String: Int] = [:],
                                          expectedErrorURLs: [String],
                                          expectedError: String? = "One or more responses had no ads",
                                          respondInline: Bool = false) {
        var requestedURLs: [String] = []
        let record: MockServerConnection.FireAndForgetHandler = { requestedURLs.append($0) }
        let respond: MockServerConnection.GetHandler = { url, _, completion in
            let response: PrebidServerResponse
            if let statusCode = statusCodes[url] {
                response = Self.serverResponse(statusCode: statusCode, data: Data())
            } else if let xml = responses[url] {
                response = Self.serverResponse(statusCode: 200, data: Data(xml.utf8))
            } else {
                XCTFail("Unexpected wrapper request: \(url)")
                return
            }
            if respondInline {
                completion(response)
            } else {
                DispatchQueue.main.async { completion(response) }
            }
        }
        let connection = MockServerConnection(onFireAndForget: Array(repeating: record, count: expectedErrorURLs.count),
                                              onGet: Array(repeating: respond, count: responses.count + statusCodes.count))
        let completed = expectation(description: "VAST load completed")
        vastAdsBuilder = VastAdsBuilder(connection: connection)
        vastAdsBuilder?.buildAds(Data(rootXML.utf8)) { ads, error in
            if let expectedError {
                XCTAssertNil(ads)
                XCTAssertTrue(error?.localizedDescription.contains(expectedError) == true,
                              "\(String(describing: error)) does not contain \(expectedError)")
            } else {
                XCTAssertNil(error)
                XCTAssertEqual(ads?.count, 1)
            }
            completed.fulfill()
        }
        wait(for: [completed], timeout: 3)
        XCTAssertEqual(requestedURLs.sorted(), expectedErrorURLs.sorted())
    }

    // The InLine Ad of `document_with_one_inline_ad.xml`, to place next to other Ads in a response.
    private func inlineAdXML() throws -> String {
        let data = try XCTUnwrap(UtilitiesForTesting.loadFileAsDataFromBundle("document_with_one_inline_ad.xml"))
        let document = String(decoding: data, as: UTF8.self)
        let start = try XCTUnwrap(document.range(of: "<Ad "))
        let end = try XCTUnwrap(document.range(of: "</Ad>", options: .backwards))
        return String(document[start.lowerBound..<end.upperBound])
    }

    // A chain of Wrappers named `<chain>-<depth>`, from `firstDepth` to `lastDepth`, each with one Error URI.
    // The last Wrapper's URI returns an empty response, which the builder rejects before parsing it.
    private func wrapperChain(_ chain: String, from firstDepth: Int, to lastDepth: Int) -> [String: String] {
        var responses = [String: String]()
        for depth in firstDepth...lastDepth {
            responses[wrapperURL(chain, depth)] = depth == lastDepth
                ? "<VAST version=\"4.3\"/>"
                : wrapperVast(wrapperURL(chain, depth + 1), errors: [wrapperErrorURL(chain, depth + 1)])
        }
        return responses
    }

    private func wrapperURL(_ chain: String, _ depth: Int) -> String {
        "http://wrapper/\(chain)-\(depth)"
    }

    private func wrapperErrorURL(_ chain: String, _ depth: Int, code: String = "[ERRORCODE]") -> String {
        "http://error/\(chain)-\(depth)?code=\(code)"
    }

    private static func serverResponse(statusCode: Int, data: Data? = nil) -> PrebidServerResponse {
        let response = PrebidServerResponse()
        response.statusCode = statusCode
        response.rawData = data
        return response
    }

}
