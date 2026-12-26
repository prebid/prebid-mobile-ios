/*   Copyright 2018-2026 Prebid.org, Inc.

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

// Pins the error `-[PBMVastResponse flattenResponseAndReturnError:]` reported on master for failed wrapper chains.
// The ObjC kept a nested failure in its out-param, went on with the remaining ads and failed at the end, so
// "No Inline Ads found" wins over a nested error, and a nested error wins over a successful sibling.
class VastResponseFlattenTest: XCTestCase {

    private let noNextResponse = "Server error: No nextResponse on a wrapper"
    private let noInlineAds = "SDK internal error: No Inline Ads found during wrapper flattening"

    private func makeResponse(ads: [VastAbstractAd]) -> VastResponse {
        let response = VastResponse()
        response.vastAbstractAds = ads
        return response
    }

    private func makeWrapper(resolvingTo nextResponse: VastResponse?) -> VastWrapperAd {
        let wrapper = VastWrapperAd()
        wrapper.vastResponse = nextResponse
        return wrapper
    }

    private func failure(of response: VastResponse) -> String? {
        do {
            _ = try response.flattenResponse()
            return nil
        } catch {
            return (error as? PBMError)?.message ?? "\(error)"
        }
    }

    // Root, then wrapper E, whose response holds wrapper F1 (resolved to an inline ad) and wrapper F2 (no response yet).
    // Master: the nested failure is remembered, E ends with no inline ads of its own to add, so the root reports "No Inline Ads".
    func testNestedWrapperWithoutResponseAfterResolvedSibling() {
        let resolved = makeWrapper(resolvingTo: makeResponse(ads: [VastInlineAd()]))
        let unresolved = makeWrapper(resolvingTo: nil)
        let wrapperE = makeWrapper(resolvingTo: makeResponse(ads: [resolved, unresolved]))
        let root = makeResponse(ads: [wrapperE])

        XCTAssertEqual(failure(of: root), noInlineAds)
    }

    // Same tree with a sibling inline ad at the root: the root has one ad to return, so the remembered nested error is reported.
    func testNestedWrapperWithoutResponseWithInlineSiblingAtRoot() {
        let resolved = makeWrapper(resolvingTo: makeResponse(ads: [VastInlineAd()]))
        let unresolved = makeWrapper(resolvingTo: nil)
        let wrapperE = makeWrapper(resolvingTo: makeResponse(ads: [resolved, unresolved]))
        let root = makeResponse(ads: [VastInlineAd(), wrapperE])

        XCTAssertEqual(failure(of: root), noNextResponse)
    }

    func testWrapperWithoutResponseReportsNoNextResponse() {
        let root = makeResponse(ads: [makeWrapper(resolvingTo: nil)])

        XCTAssertEqual(failure(of: root), noNextResponse)
    }

    func testResolvedWrapperFlattensToItsInlineAd() throws {
        let inlineAd = VastInlineAd()
        let root = makeResponse(ads: [makeWrapper(resolvingTo: makeResponse(ads: [inlineAd]))])

        let ads = try root.flattenResponse()

        XCTAssertEqual(ads.count, 1)
        XCTAssertTrue(ads.first === inlineAd)
    }

    func testEmptyResponseReportsNoInlineAds() {
        XCTAssertEqual(failure(of: makeResponse(ads: [])), noInlineAds)
    }

    // MARK: - Wrapper verifications

    private func makeResource(vendor: String?,
                              url: String = "https://example.com/omid.js",
                              params: String? = "p=1") -> VideoVerificationResource {
        let resource = VideoVerificationResource()
        resource.vendorKey = vendor
        resource.url = url
        resource.params = params
        return resource
    }

    // Root wrapper first, inline ad last: the order Android uses.
    func testWrapperVerificationsAreAddedToTheInlineAd() throws {
        let inlineAd = VastInlineAd()
        inlineAd.verificationParameters.verificationResources = [makeResource(vendor: "inline")]

        let innerWrapper = makeWrapper(resolvingTo: makeResponse(ads: [inlineAd]))
        innerWrapper.verificationParameters.verificationResources = [makeResource(vendor: "inner")]

        let outerWrapper = makeWrapper(resolvingTo: makeResponse(ads: [innerWrapper]))
        outerWrapper.verificationParameters.verificationResources = [makeResource(vendor: "outer")]

        _ = try makeResponse(ads: [outerWrapper]).flattenResponse()

        XCTAssertEqual(inlineAd.verificationParameters.verificationResources.map(\.vendorKey), ["outer", "inner", "inline"])
    }

    func testWrapperVerificationsAreAddedToAnInlineAdWithoutItsOwn() throws {
        let inlineAd = VastInlineAd()
        let wrapper = makeWrapper(resolvingTo: makeResponse(ads: [inlineAd]))
        wrapper.verificationParameters.verificationResources = [makeResource(vendor: "wrapper")]

        _ = try makeResponse(ads: [wrapper]).flattenResponse()

        XCTAssertEqual(inlineAd.verificationParameters.verificationResources.map(\.vendorKey), ["wrapper"])
    }

    func testWrapperVerificationTheInlineAdAlreadyHasIsSkipped() throws {
        let inlineAd = VastInlineAd()
        inlineAd.verificationParameters.verificationResources = [makeResource(vendor: "vendor")]

        let wrapper = makeWrapper(resolvingTo: makeResponse(ads: [inlineAd]))
        wrapper.verificationParameters.verificationResources = [makeResource(vendor: "vendor")]

        _ = try makeResponse(ads: [wrapper]).flattenResponse()

        XCTAssertEqual(inlineAd.verificationParameters.verificationResources.count, 1)
    }

    // OM SDK gets the URL alone when the vendor or the parameters are empty, so these are one script.
    func testVerificationsThatDifferOnlyInUnusedFieldsAreOneScript() throws {
        let inlineAd = VastInlineAd()
        inlineAd.verificationParameters.verificationResources = [makeResource(vendor: "vendor", params: nil)]

        let innerWrapper = makeWrapper(resolvingTo: makeResponse(ads: [inlineAd]))
        innerWrapper.verificationParameters.verificationResources = [makeResource(vendor: "vendor", params: "")]

        let outerWrapper = makeWrapper(resolvingTo: makeResponse(ads: [innerWrapper]))
        outerWrapper.verificationParameters.verificationResources = [makeResource(vendor: nil), makeResource(vendor: "")]

        _ = try makeResponse(ads: [outerWrapper]).flattenResponse()

        XCTAssertEqual(inlineAd.verificationParameters.verificationResources.count, 1)
    }

    func testVerificationRepeatedInAnInlineOnlyResponseIsSkipped() throws {
        let inlineAd = VastInlineAd()
        inlineAd.verificationParameters.verificationResources = [
            makeResource(vendor: "first"),
            makeResource(vendor: "first"),
            makeResource(vendor: "second")
        ]

        _ = try makeResponse(ads: [inlineAd]).flattenResponse()

        XCTAssertEqual(inlineAd.verificationParameters.verificationResources.map(\.vendorKey), ["first", "second"])
    }

    func testVerificationRepeatedInAnInlineAdBehindAWrapperWithoutVerificationsIsSkipped() throws {
        let inlineAd = VastInlineAd()
        inlineAd.verificationParameters.verificationResources = [makeResource(vendor: "vendor"), makeResource(vendor: "vendor")]

        let wrapper = makeWrapper(resolvingTo: makeResponse(ads: [inlineAd]))

        _ = try makeResponse(ads: [wrapper]).flattenResponse()

        XCTAssertEqual(inlineAd.verificationParameters.verificationResources.count, 1)
    }

    func testVerificationsWithDifferentParametersAreKept() throws {
        let inlineAd = VastInlineAd()
        inlineAd.verificationParameters.verificationResources = [makeResource(vendor: "vendor", params: "p=1")]

        let wrapper = makeWrapper(resolvingTo: makeResponse(ads: [inlineAd]))
        wrapper.verificationParameters.verificationResources = [makeResource(vendor: "vendor", params: "p=2")]

        _ = try makeResponse(ads: [wrapper]).flattenResponse()

        XCTAssertEqual(inlineAd.verificationParameters.verificationResources.map(\.params), ["p=2", "p=1"])
    }

    func testWrapperUnsupportedVerificationIsReplacedByInlineOMIDDuplicate() throws {
        let inlineResource = makeResource(vendor: "vendor")
        inlineResource.apiFramework = "omid"
        let inlineAd = VastInlineAd()
        inlineAd.verificationParameters.verificationResources = [inlineResource]

        let wrapperResource = makeResource(vendor: "vendor")
        wrapperResource.apiFramework = "other"
        let wrapper = makeWrapper(resolvingTo: makeResponse(ads: [inlineAd]))
        wrapper.verificationParameters.verificationResources = [wrapperResource]

        _ = try makeResponse(ads: [wrapper]).flattenResponse()

        XCTAssertEqual(inlineAd.verificationParameters.verificationResources.count, 1)
        XCTAssertEqual(inlineAd.verificationParameters.verificationResources.first?.apiFramework, "omid")
    }
}
