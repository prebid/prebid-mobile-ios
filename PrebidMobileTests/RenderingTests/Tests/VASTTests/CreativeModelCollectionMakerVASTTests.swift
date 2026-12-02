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
@_spi(PBMInternal) @testable import PrebidMobile

class CreativeModelCollectionMakerVASTTests: XCTestCase {

    private let connection = UtilitiesForTesting.createConnectionForMockedTest()

    private let adConfiguration: AdConfiguration = {
        let adConfiguration = AdConfiguration()
        adConfiguration.adFormats = [.video]
        return adConfiguration
    }()

    func testMakeCompanionAd() throws {
        let data = try XCTUnwrap(UtilitiesForTesting.loadFileAsDataFromBundle("VAST_with_companion.xml"))

        let response = try loadResponse(fromVAST: data).get()
        let models = try makeModels(from: response).get()

        XCTAssertEqual(models.count, 2)
        XCTAssertTrue(models[0].hasCompanionAd)
        XCTAssertFalse(models[0].isCompanionAd)
        XCTAssertFalse(models[1].hasCompanionAd)
        XCTAssertTrue(models[1].isCompanionAd)
    }

    // Regression: a CompanionAds creative listed before the Linear one used to crash with
    // -[VastCreativeCompanionAds bestMediaFile]: unrecognized selector.
    func testMakeCompanionAd_companionBeforeLinear() throws {
        // Reuse VAST_with_companion.xml, swapping its two <Creative> blocks so CompanionAds comes first.
        guard let data = UtilitiesForTesting.loadFileAsDataFromBundle("VAST_with_companion.xml"),
              let xml = String(data: data, encoding: .utf8),
              let linearStart = xml.range(of: "<Creative id=\"540069340\">"),
              let companionStart = xml.range(of: "<Creative id=\"540069343\">"),
              let creativesEnd = xml.range(of: "</Creatives>") else {
            XCTFail("VAST_with_companion.xml is missing or its Creative ids changed")
            return
        }
        let head = String(xml[..<linearStart.lowerBound])
        let linearBlock = String(xml[linearStart.lowerBound..<companionStart.lowerBound])
        let companionBlock = String(xml[companionStart.lowerBound..<creativesEnd.lowerBound])
        let tail = String(xml[creativesEnd.lowerBound...])
        let reordered = head + companionBlock + "\n" + linearBlock + tail

        let response = try loadResponse(fromVAST: Data(reordered.utf8)).get()

        // The swap depends on the creative order in the shared fixture. Make sure CompanionAds really comes first.
        XCTAssertTrue((response.ads?.first as? VastInlineAd)?.creatives.first is VastCreativeCompanionAds)

        let models = try makeModels(from: response).get()

        XCTAssertEqual(models.count, 2)
        XCTAssertTrue(models[0].hasCompanionAd)
        XCTAssertFalse(models[0].isCompanionAd)
        XCTAssertFalse(models[1].hasCompanionAd)
        XCTAssertTrue(models[1].isCompanionAd)
    }

    func testMakeCompanionAd_empty() throws {
        let data = try XCTUnwrap(UtilitiesForTesting.loadFileAsDataFromBundle("VAST_with_empty_companion.xml"))

        let response = try loadResponse(fromVAST: data).get()
        let models = try makeModels(from: response).get()

        XCTAssertEqual(models.count, 1)
        XCTAssertFalse(models.first!.hasCompanionAd)
        XCTAssertFalse(models.first!.isCompanionAd)
    }

    // MARK: - Linear creative selection

    // Validation (`VastAdsBuilder.hasValidMedia(_:)`) accepts a response if any Linear creative is playable,
    // so the maker has to render that creative rather than fail on the first Linear it sees.
    func testMakeModels_unsupportedLinearBeforeSupportedLinear() throws {
        let xml = Self.vast(ads: [
            Self.inlineAd(id: "1", creatives: [
                Self.linear(mimeType: "application/javascript", mediaURL: "https://example.com/vpaid.js", duration: "00:00:10"),
                Self.linear(mimeType: "video/mp4", mediaURL: "https://example.com/video.mp4", duration: "00:00:15"),
            ])
        ])

        let models = try makeModels(fromVAST: xml).get()

        XCTAssertEqual(models.count, 1)
        XCTAssertEqual(models.first?.videoFileURL, "https://example.com/video.mp4")
        XCTAssertEqual(models.first?.displayDurationInSeconds, 15)
    }

    func testMakeModels_supportedLinearBeforeUnsupportedLinear() throws {
        let xml = Self.vast(ads: [
            Self.inlineAd(id: "1", creatives: [
                Self.linear(mimeType: "video/mp4", mediaURL: "https://example.com/video.mp4", duration: "00:00:15"),
                Self.linear(mimeType: "application/javascript", mediaURL: "https://example.com/vpaid.js", duration: "00:00:10"),
            ])
        ])

        let models = try makeModels(fromVAST: xml).get()

        XCTAssertEqual(models.count, 1)
        XCTAssertEqual(models.first?.videoFileURL, "https://example.com/video.mp4")
        XCTAssertEqual(models.first?.displayDurationInSeconds, 15)
    }

    // The same disagreement across ads: the first ad has no playable Linear, the second one does.
    // Everything in the models has to come from the ad that gets rendered.
    func testMakeModels_unplayableAdBeforePlayableAd() throws {
        let xml = Self.vast(ads: [
            Self.inlineAd(id: "1", creatives: [
                Self.linear(mimeType: "application/javascript", mediaURL: "https://example.com/vpaid.js", duration: "00:00:10"),
                Self.companion(imageURL: "https://example.com/companion-1.png"),
            ]),
            Self.inlineAd(id: "2", creatives: [
                Self.linear(mimeType: "video/mp4", mediaURL: "https://example.com/video.mp4", duration: "00:00:15"),
                Self.companion(imageURL: "https://example.com/companion-2.png"),
            ]),
        ])

        let models = try makeModels(fromVAST: xml).get()

        XCTAssertEqual(models.count, 2)
        XCTAssertEqual(models.first?.videoFileURL, "https://example.com/video.mp4")
        XCTAssertEqual(models.first?.displayDurationInSeconds, 15)

        let impressionKey = TrackingEventDescription.getDescription(.impression)
        XCTAssertEqual(models.first?.trackingURLs[impressionKey], ["https://example.com/imp/2"])

        let companionHTML = try XCTUnwrap(models.last?.html)
        XCTAssertEqual(models.last?.isCompanionAd, true)
        XCTAssertTrue(companionHTML.contains("https://example.com/companion-2.png"))
        XCTAssertFalse(companionHTML.contains("https://example.com/companion-1.png"))
    }

    func testMakeModels_noSupportedMediaIsRejectedByValidation() {
        let xml = Self.vast(ads: [
            Self.inlineAd(id: "1", creatives: [
                Self.linear(mimeType: "application/javascript", mediaURL: "https://example.com/vpaid.js"),
            ]),
            Self.inlineAd(id: "2", creatives: [
                Self.linear(mimeType: "video/x-flv", mediaURL: "https://example.com/video.flv"),
            ]),
        ])

        guard case .failure(let error) = makeModels(fromVAST: xml) else {
            XCTFail("Expected the response to be rejected")
            return
        }

        XCTAssertEqual(error.code, PBMErrorCode.fileNotFound.rawValue)
        XCTAssertEqual(error.localizedDescription, "No Valid Media")
    }

    // The maker can also be called without the validation step, so it reports these cases on its own.
    func testMakeModels_noLinearCreative() {
        let ad = VastInlineAd()
        ad.creatives.append(VastCreativeCompanionAds())
        let response = AdRequestResponseVAST()
        response.ads = [ad]

        guard case .failure(let error) = makeModels(from: response) else {
            XCTFail("Expected a failure for an ad without a Linear creative")
            return
        }

        XCTAssertEqual(error.code, PBMErrorCode.generalLinear.rawValue)
        XCTAssertEqual(error.localizedDescription, "No creative")
    }

    // "No creative" means that no ad has a Linear creative, "No suitable media file" that there is
    // a Linear one but none of them is playable.
    func testMakeModels_makerErrors() {
        let unsupportedMediaFile = VastMediaFile()
        unsupportedMediaFile.type = "application/javascript"
        unsupportedMediaFile.mediaURI = "https://example.com/vpaid.js"

        let unplayableLinear = VastCreativeLinear()
        unplayableLinear.duration = 15
        unplayableLinear.mediaFiles.append(unsupportedMediaFile)

        let unplayableAd = VastInlineAd()
        unplayableAd.creatives.append(unplayableLinear)

        let companionOnlyAd = VastInlineAd()
        companionOnlyAd.creatives.append(VastCreativeCompanionAds())

        let cases: [(ads: [VastAbstractAd], code: PBMErrorCode, message: String)] = [
            ([], .generalLinear, "No creative"),
            ([VastInlineAd()], .generalLinear, "No creative"),
            ([companionOnlyAd, VastInlineAd()], .generalLinear, "No creative"),
            ([unplayableAd], .fileNotFound, "No suitable media file"),
            ([companionOnlyAd, unplayableAd], .fileNotFound, "No suitable media file"),
        ]

        for (index, testCase) in cases.enumerated() {
            let response = AdRequestResponseVAST()
            response.ads = testCase.ads

            guard case .failure(let error) = makeModels(from: response) else {
                XCTFail("Case \(index): expected makeModels to fail")
                continue
            }

            XCTAssertEqual(error.code, testCase.code.rawValue, "case \(index)")
            XCTAssertEqual(error.localizedDescription, testCase.message, "case \(index)")
        }
    }

    // MARK: - Error URIs

    // The Linear creative model carries the Error URIs of the InLine ad and of the Wrapper that led to it,
    // which `CreativeFactoryJob` requests when the video fails. The end card model has none.
    func testMakeModels_errorURIsOfInlineAdAndWrapper() throws {
        MockServer.shared.reset()
        defer { MockServer.shared.reset() }

        let inlineXML = Self.vast(ads: [
            Self.inlineAd(id: "1",
                          errorURIs: ["https://example.com/error/inline-1?code=[ERRORCODE]",
                                      "https://example.com/error/inline-2?code=[ERRORCODE]"],
                          creatives: [
                            Self.linear(mimeType: "video/mp4", mediaURL: "https://example.com/video.mp4"),
                            Self.companion(imageURL: "https://example.com/companion.png"),
                          ])
        ])
        MockServer.shared.resetRules([
            MockServerRule(urlNeedle: "example.com/inline.xml",
                           mimeType: MockServerMimeType.XML.rawValue,
                           connectionID: connection.internalID,
                           strResponse: inlineXML)
        ])

        let wrapperXML = """
        <VAST version="3.0">
          <Ad id="wrapper">
            <Wrapper>
              <AdSystem>test</AdSystem>
              <VASTAdTagURI><![CDATA[https://example.com/inline.xml]]></VASTAdTagURI>
              <Error><![CDATA[https://example.com/error/wrapper?code=[ERRORCODE]]]></Error>
              <Impression><![CDATA[https://example.com/imp/wrapper]]></Impression>
            </Wrapper>
          </Ad>
        </VAST>
        """

        let models = try makeModels(fromVAST: wrapperXML).get()

        XCTAssertEqual(models.count, 2)
        let errorKey = TrackingEventDescription.getDescription(.error)
        XCTAssertEqual(models.first?.trackingURLs[errorKey], [
            "https://example.com/error/inline-1?code=[ERRORCODE]",
            "https://example.com/error/inline-2?code=[ERRORCODE]",
            "https://example.com/error/wrapper?code=[ERRORCODE]",
        ])
        XCTAssertEqual(models.last?.isCompanionAd, true)
        XCTAssertNil(models.last?.trackingURLs[errorKey])
    }

    // MARK: - Verifications

    // Both creative models carry the verifications of the InLine ad followed by those the Wrapper adds,
    // which `VideoCreative` starts the Open Measurement session with. A script the Wrapper repeats is not added twice.
    func testMakeModels_verificationsOfInlineAdAndWrapper() throws {
        MockServer.shared.reset()
        defer { MockServer.shared.reset() }

        let inlineXML = Self.vast(ads: [
            Self.inlineAd(id: "1",
                          verifications: Self.verifications(vendors: ["inline"]),
                          creatives: [
                            Self.linear(mimeType: "video/mp4", mediaURL: "https://example.com/video.mp4"),
                            Self.companion(imageURL: "https://example.com/companion.png"),
                          ])
        ])
        MockServer.shared.resetRules([
            MockServerRule(urlNeedle: "example.com/inline.xml",
                           mimeType: MockServerMimeType.XML.rawValue,
                           connectionID: connection.internalID,
                           strResponse: inlineXML)
        ])

        let wrapperXML = """
        <VAST version="4.2">
          <Ad id="wrapper">
            <Wrapper>
              <AdSystem>test</AdSystem>
              <VASTAdTagURI><![CDATA[https://example.com/inline.xml]]></VASTAdTagURI>
              <Impression><![CDATA[https://example.com/imp/wrapper]]></Impression>
              \(Self.verifications(vendors: ["inline", "wrapper"]))
            </Wrapper>
          </Ad>
        </VAST>
        """

        let models = try makeModels(fromVAST: wrapperXML).get()

        XCTAssertEqual(models.count, 2)
        for model in models {
            let resources = model.verificationParameters?.verificationResources ?? []

            XCTAssertEqual(resources.map(\.vendorKey), ["inline", "wrapper"], "isCompanionAd: \(model.isCompanionAd)")
            XCTAssertEqual(resources.map(\.url), ["https://inline.example.com/omid.js", "https://wrapper.example.com/omid.js"])
            XCTAssertEqual(resources.map(\.params), ["vendor=inline", "vendor=wrapper"])
        }
    }

    // MARK: - Linear tracking events

    // The player reports a skip and the close of the video under `TrackingEvent` keys. VAST 3 and 4
    // name these events `skip` and `closeLinear`, so their URLs were never requested.
    func testMakeModels_skipAndCloseLinearURLsUnderPlayerKeys() throws {
        let model = try makeLinearModel(trackingEvents: """
            <Tracking event="skip"><![CDATA[https://example.com/skip]]></Tracking>
            <Tracking event="close"><![CDATA[https://example.com/close]]></Tracking>
            <Tracking event="closeLinear"><![CDATA[https://example.com/closeLinear]]></Tracking>
            """)

        XCTAssertEqual(model.trackingURLs[TrackingEvent.skip.description], ["https://example.com/skip"])
        // VAST 3.0 lists `close` for Linear creatives next to `closeLinear`, so both are requested.
        XCTAssertEqual(model.trackingURLs[TrackingEvent.closeLinear.description],
                       ["https://example.com/closeLinear", "https://example.com/close"])
    }

    func testMakeModels_urlUnderCloseAndCloseLinearIsRequestedOnce() throws {
        let model = try makeLinearModel(trackingEvents: """
            <Tracking event="close"><![CDATA[https://example.com/close]]></Tracking>
            <Tracking event="closeLinear"><![CDATA[https://example.com/close]]></Tracking>
            """)

        XCTAssertEqual(model.trackingURLs[TrackingEvent.closeLinear.description], ["https://example.com/close"])
    }

    // The URLs of the InLine ad, then those of the Wrapper that led to it.
    func testMakeModels_skipAndCloseLinearURLsOfInlineAdAndWrapper() throws {
        MockServer.shared.reset()
        defer { MockServer.shared.reset() }

        mockResponses([
            "example.com/inline.xml": Self.vast(ads: [
                Self.inlineAd(id: "1", creatives: [
                    Self.linear(mimeType: "video/mp4", mediaURL: "https://example.com/video.mp4", trackingEvents: """
                        <Tracking event="skip"><![CDATA[https://example.com/skip/inline]]></Tracking>
                        <Tracking event="closeLinear"><![CDATA[https://example.com/closeLinear/inline]]></Tracking>
                        """)
                ])
            ]),
        ])

        let wrapperXML = Self.vast(ads: [
            Self.wrapperAd(vastAdTagURI: "https://example.com/inline.xml", trackingEvents: """
                <Tracking event="skip"><![CDATA[https://example.com/skip/wrapper]]></Tracking>
                <Tracking event="closeLinear"><![CDATA[https://example.com/closeLinear/wrapper]]></Tracking>
                """)
        ])

        let model = try XCTUnwrap(makeModels(fromVAST: wrapperXML).get().first)

        XCTAssertEqual(model.trackingURLs[TrackingEvent.skip.description],
                       ["https://example.com/skip/inline", "https://example.com/skip/wrapper"])
        XCTAssertEqual(model.trackingURLs[TrackingEvent.closeLinear.description],
                       ["https://example.com/closeLinear/inline", "https://example.com/closeLinear/wrapper"])
    }

    // VAST 4.3, section 3.13: the close of an end card is reported as the close of the Linear creative.
    func testMakeModels_endCardHasCloseLinearURLsOfTheLinearCreative() throws {
        let models = try makeModels(fromVAST: Self.vast(ads: [
            Self.inlineAd(id: "1", creatives: [
                Self.linear(mimeType: "video/mp4", mediaURL: "https://example.com/video.mp4", trackingEvents: """
                    <Tracking event="closeLinear"><![CDATA[https://example.com/closeLinear]]></Tracking>
                    """),
                Self.companion(imageURL: "https://example.com/companion.png"),
            ])
        ])).get()

        XCTAssertEqual(models.count, 2)
        XCTAssertEqual(models.last?.isCompanionAd, true)
        XCTAssertEqual(models.last?.trackingURLs[TrackingEvent.closeLinear.description], ["https://example.com/closeLinear"])
    }

    func testMakeModels_vast2CloseURL() throws {
        let model = try makeLinearModel(trackingEvents: """
            <Tracking event="close"><![CDATA[https://example.com/close]]></Tracking>
            """)

        XCTAssertEqual(model.trackingURLs[TrackingEvent.closeLinear.description], ["https://example.com/close"])
        XCTAssertNil(model.trackingURLs[TrackingEvent.skip.description])
    }

    // The tracker requests the URLs stored under the player's key.
    func testMakeModels_skipEventRequestsVastSkipURL() throws {
        let model = try makeLinearModel(trackingEvents: """
            <Tracking event="skip"><![CDATA[https://example.com/skip]]></Tracking>
            """)

        var requestedURLs: [String] = []
        let connection = MockServerConnection(onFireAndForget: [{ requestedURLs.append($0) }])
        AdModelEventTracker(creativeModel: model, serverConnection: connection).trackEvent(.skip)

        XCTAssertEqual(requestedURLs, ["https://example.com/skip"])
    }

    func testMakeModels_skipOffsetPercentageOfDuration() throws {
        let model = try makeLinearModel(duration: "00:00:20", skipOffset: "25%")

        XCTAssertEqual(model.skipOffset, 5)
    }

    // Offsets in seconds, ordered by offset. URLs with the same offset keep their order: the InLine ad's,
    // then the Wrapper's. A tracker without an offset is left out.
    func testMakeModels_progressURLsOfInlineAdAndWrapper() throws {
        MockServer.shared.reset()
        defer { MockServer.shared.reset() }

        let inlineXML = Self.vast(ads: [
            Self.inlineAd(id: "1", creatives: [
                Self.linear(mimeType: "video/mp4", mediaURL: "https://example.com/video.mp4", duration: "00:00:20", trackingEvents: """
                    <Tracking event="progress" offset="100%"><![CDATA[https://example.com/progress/inline-100]]></Tracking>
                    <Tracking event="progress" offset="50%"><![CDATA[https://example.com/progress/inline-50]]></Tracking>
                    <Tracking event="progress" offset="00:00:05"><![CDATA[https://example.com/progress/inline-5s]]></Tracking>
                    <Tracking event="progress"><![CDATA[https://example.com/progress/inline-no-offset]]></Tracking>
                    """)
            ])
        ])
        mockResponses(["example.com/inline.xml": inlineXML])

        let wrapperXML = Self.vast(ads: [
            Self.wrapperAd(vastAdTagURI: "https://example.com/inline.xml", trackingEvents: """
                <Tracking event="progress" offset="25%"><![CDATA[https://example.com/progress/wrapper-25]]></Tracking>
                <Tracking event="progress" offset="00:00:10.000"><![CDATA[https://example.com/progress/wrapper-10s]]></Tracking>
                """)
        ])

        let model = try XCTUnwrap(makeModels(fromVAST: wrapperXML).get().first)

        XCTAssertEqual(model.progressTrackingURLs.map(\.offset), [5, 5, 10, 10, 20])
        XCTAssertEqual(model.progressTrackingURLs.map(\.url), [
            "https://example.com/progress/inline-5s",
            "https://example.com/progress/wrapper-25",
            "https://example.com/progress/inline-50",
            "https://example.com/progress/wrapper-10s",
            "https://example.com/progress/inline-100",
        ])
    }

    // MARK: - ClickThrough

    // An InLine ad without a ClickThrough takes the one of the closest Wrapper (VAST 4.3, section 2.3.5.2).
    func testMakeModels_clickThroughOfClosestWrapper() throws {
        MockServer.shared.reset()
        defer { MockServer.shared.reset() }

        mockResponses([
            "example.com/inline.xml": Self.vast(ads: [
                Self.inlineAd(id: "1", creatives: [
                    Self.linear(mimeType: "video/mp4", mediaURL: "https://example.com/video.mp4")
                ])
            ]),
            "example.com/inner-wrapper.xml": Self.vast(ads: [
                Self.wrapperAd(vastAdTagURI: "https://example.com/inline.xml", clickThrough: "https://example.com/click/inner-wrapper")
            ]),
        ])

        let outerWrapperXML = Self.vast(ads: [
            Self.wrapperAd(vastAdTagURI: "https://example.com/inner-wrapper.xml", clickThrough: "https://example.com/click/outer-wrapper")
        ])

        let model = try XCTUnwrap(makeModels(fromVAST: outerWrapperXML).get().first)

        XCTAssertEqual(model.clickThroughURL, "https://example.com/click/inner-wrapper")
    }

    func testMakeModels_inlineClickThroughWinsOverWrapper() throws {
        MockServer.shared.reset()
        defer { MockServer.shared.reset() }

        mockResponses([
            "example.com/inline.xml": Self.vast(ads: [
                Self.inlineAd(id: "1", creatives: [
                    Self.linear(mimeType: "video/mp4", mediaURL: "https://example.com/video.mp4", clickThrough: "https://example.com/click/inline")
                ])
            ]),
        ])

        let wrapperXML = Self.vast(ads: [
            Self.wrapperAd(vastAdTagURI: "https://example.com/inline.xml", clickThrough: "https://example.com/click/wrapper")
        ])

        let model = try XCTUnwrap(makeModels(fromVAST: wrapperXML).get().first)

        XCTAssertEqual(model.clickThroughURL, "https://example.com/click/inline")
    }

    // MARK: - Helpers

    /// The Linear creative model of an InLine response with one Linear creative.
    private func makeLinearModel(duration: String = "00:00:15",
                                 skipOffset: String? = nil,
                                 trackingEvents: String = "") throws -> CreativeModel {
        let xml = Self.vast(ads: [
            Self.inlineAd(id: "1", creatives: [
                Self.linear(mimeType: "video/mp4",
                            mediaURL: "https://example.com/video.mp4",
                            duration: duration,
                            skipOffset: skipOffset,
                            trackingEvents: trackingEvents)
            ])
        ])
        return try XCTUnwrap(makeModels(fromVAST: xml).get().first)
    }

    /// Serves each VAST document at the URL that contains its key.
    private func mockResponses(_ responses: [String: String]) {
        MockServer.shared.resetRules(responses.map { urlNeedle, xml in
            MockServerRule(urlNeedle: urlNeedle,
                           mimeType: MockServerMimeType.XML.rawValue,
                           connectionID: connection.internalID,
                           strResponse: xml)
        })
    }

    /// Parses and validates VAST with `AdRequesterVAST`, the first step of `AdLoadManagerVAST`.
    private func loadResponse(fromVAST data: Data) -> Result<AdRequestResponseVAST, NSError> {
        let adLoadManager = MockPBMAdLoadManagerVAST(bid: RawWinningBidFabricator.makeWinningBid(price: 0.1, bidder: "bidder", cacheID: "cache-id"), connection: connection, adConfiguration: adConfiguration)

        var result: Result<AdRequestResponseVAST, NSError>?
        let requestCompletedExpectation = expectation(description: "Expected VAST Load to complete")

        adLoadManager.mock_requestCompletedSuccess = { response in
            result = .success(response)
            requestCompletedExpectation.fulfill()
        }

        adLoadManager.mock_requestCompletedFailure = { error in
            result = .failure(error as NSError)
            requestCompletedExpectation.fulfill()
        }

        let requester = AdRequesterVAST(serverConnection: connection, adConfiguration: adConfiguration)
        requester.adLoadManager = adLoadManager
        requester.buildAdsArray(data)

        waitForExpectations(timeout: 2)

        return result ?? .failure(Self.noCallbackError)
    }

    /// Builds the creative models with `CreativeModelCollectionMakerVAST`, the second step of `AdLoadManagerVAST`.
    private func makeModels(from response: AdRequestResponseVAST) -> Result<[CreativeModel], NSError> {
        let modelMaker = CreativeModelCollectionMakerVAST(serverConnection: connection, adConfiguration: adConfiguration)

        var result: Result<[CreativeModel], NSError>?
        let makeModelsExpectation = expectation(description: "makeModels callback called")

        modelMaker.makeModels(response,
                              successCallback: { models in
            result = .success(models)
            makeModelsExpectation.fulfill()
        },
                              failureCallback: { error in
            result = .failure(error as NSError)
            makeModelsExpectation.fulfill()
        })

        waitForExpectations(timeout: 3)

        return result ?? .failure(Self.noCallbackError)
    }

    /// Runs inline VAST through both steps.
    private func makeModels(fromVAST xml: String) -> Result<[CreativeModel], NSError> {
        loadResponse(fromVAST: Data(xml.utf8)).flatMap(makeModels(from:))
    }

    private static let noCallbackError = NSError(domain: "CreativeModelCollectionMakerVASTTests", code: 0)

    private static func vast(ads: [String]) -> String {
        "<VAST version=\"3.0\">\(ads.joined())</VAST>"
    }

    private static func inlineAd(id: String, errorURIs: [String] = [], verifications: String = "", creatives: [String]) -> String {
        """
        <Ad id="\(id)">
          <InLine>
            <AdSystem>test</AdSystem>
            <AdTitle>t</AdTitle>
            <Impression><![CDATA[https://example.com/imp/\(id)]]></Impression>
            \(errorURIs.map { "<Error><![CDATA[\($0)]]></Error>" }.joined())
            \(verifications)
            <Creatives>\(creatives.joined())</Creatives>
          </InLine>
        </Ad>
        """
    }

    private static func verifications(vendors: [String]) -> String {
        let verifications = vendors.map { vendor in
            """
            <Verification vendor="\(vendor)">
              <JavaScriptResource apiFramework="omid"><![CDATA[https://\(vendor).example.com/omid.js]]></JavaScriptResource>
              <VerificationParameters><![CDATA[vendor=\(vendor)]]></VerificationParameters>
            </Verification>
            """
        }

        return "<AdVerifications>\(verifications.joined())</AdVerifications>"
    }

    private static func linear(mimeType: String,
                               mediaURL: String,
                               duration: String = "00:00:15",
                               skipOffset: String? = nil,
                               trackingEvents: String = "",
                               clickThrough: String? = nil) -> String {
        """
        <Creative>
          <Linear\(skipOffset.map { " skipoffset=\"\($0)\"" } ?? "")>
            <Duration>\(duration)</Duration>
            <TrackingEvents>\(trackingEvents)</TrackingEvents>
            \(clickThrough.map { "<VideoClicks><ClickThrough><![CDATA[\($0)]]></ClickThrough></VideoClicks>" } ?? "")
            <MediaFiles>
              <MediaFile delivery="progressive" type="\(mimeType)" width="640" height="480"><![CDATA[\(mediaURL)]]></MediaFile>
            </MediaFiles>
          </Linear>
        </Creative>
        """
    }

    // A Wrapper whose Linear creative adds tracking to, or a ClickThrough for, the ad it leads to.
    private static func wrapperAd(vastAdTagURI: String, trackingEvents: String = "", clickThrough: String? = nil) -> String {
        """
        <Ad id="wrapper">
          <Wrapper>
            <AdSystem>test</AdSystem>
            <VASTAdTagURI><![CDATA[\(vastAdTagURI)]]></VASTAdTagURI>
            <Impression><![CDATA[https://example.com/imp/wrapper]]></Impression>
            <Creatives>
              <Creative>
                <Linear>
                  <TrackingEvents>\(trackingEvents)</TrackingEvents>
                  \(clickThrough.map { "<VideoClicks><ClickThrough><![CDATA[\($0)]]></ClickThrough></VideoClicks>" } ?? "")
                </Linear>
              </Creative>
            </Creatives>
          </Wrapper>
        </Ad>
        """
    }

    private static func companion(imageURL: String) -> String {
        """
        <Creative>
          <CompanionAds>
            <Companion width="300" height="250">
              <StaticResource creativeType="image/png"><![CDATA[\(imageURL)]]></StaticResource>
              <CompanionClickThrough><![CDATA[https://example.com/click]]></CompanionClickThrough>
            </Companion>
          </CompanionAds>
        </Creative>
        """
    }
}
