//
// Copyright 2018-2025 Prebid.org, Inc.

// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at

// http://www.apache.org/licenses/LICENSE-2.0

// Unless required by applicable law or agreed to in writing, software
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
//

import Foundation

/// This class is analogous to the <VAST> tag at the root of a Vast XML doc.
class VastResponse: NSObject {

    // TODO: Refactor VastResponse.nextResponse and VastWrapperAd.vastResponse together.

    var nextResponse: VastResponse?
    /// The Wrapper whose VASTAdTagURI returned this response; nil for the root response.
    weak var parentWrapper: VastWrapperAd?
    /// The `<VAST>`-level `<Error>` URIs. VAST 4.3 allows more than one.
    var noAdsResponseURIs = [String]()
    // TODO: should be readonly
    var vastAbstractAds = [VastAbstractAd]()
    var version: String?

    override init() {
        super.init()
    }

    // TODO: Check support for adPods

    // Flatten response compacts all the chaining <Wrapper> tags in a Vast response.

    // <Wrapper> tags can chain but ultimately terminate in an <InLine> tag.
    // <Wrapper> tags may have an optional <Creative> tag. If the creative is of type <Linear> or <NonLinear>, then we are to
    // take the tracking information and add it to the terminating <InLine> tag's creative.
    // If it's of type Companion, then we are to keep the companion in a separate data structure (something we don't currently support)

    func flattenResponse() throws -> [VastAbstractAd] {
        var inlineAdAccumulator = [VastAbstractAd]()
        var nestedError: Error?

        for ad in vastAbstractAds {
            if let inlineAd = ad as? VastInlineAd {
                // An inline ad can list the same script twice, with or without wrappers above it.
                let resources = inlineAd.verificationParameters.verificationResources
                inlineAd.verificationParameters.verificationResources = Self.uniqueVerifications(resources)
                inlineAdAccumulator.append(inlineAd)
            } else if let wrapper = ad as? VastWrapperAd {
                // If this is a wrapper then we should have a nextResponse child
                guard let unwrappedVastResponse = wrapper.vastResponse else {
                    throw Self.error(message: "No nextResponse on a wrapper", type: PBMErrorType.serverError)
                }

                do {
                    // Start by "flattening" it such that any Wrappers Ads in its ads array are resolved into Inline Ads.
                    let inlineAdsFromWrapper = try unwrappedVastResponse.flattenResponse()

                    // Copy our tracking info onto the inline ads
                    unwrappedVastResponse.copyTracking(fromWrapper: wrapper, toInlineAds: inlineAdsFromWrapper)
                    unwrappedVastResponse.copyVerifications(fromWrapper: wrapper, toInlineAds: inlineAdsFromWrapper)
                    inlineAdAccumulator.append(contentsOf: inlineAdsFromWrapper)
                } catch {
                    // The ObjC left the nested error in its out-param and went on with the remaining ads;
                    // its only caller fails when that out-param is set.
                    nestedError = error
                }
            } else {
                throw Self.error(message: "Encountered unexpected class type: \(ad)", type: PBMErrorType.internalError)
            }
        }

        // Post-flattening, we should have at least 1 ad
        if inlineAdAccumulator.isEmpty {
            throw Self.error(message: "No Inline Ads found during wrapper flattening", type: PBMErrorType.internalError)
        }

        if let nestedError {
            throw nestedError
        }

        return inlineAdAccumulator
    }

    // MARK: - Private

    // Matches `+[PBMError createError:message:type:]`, which logged the error it created.
    private static func error(message: String, type: PBMErrorType) -> PBMError {
        let error = PBMError.error(message: message, type: type)
        Log.error("\(error)")
        return error
    }

    // Puts the verifications of the wrapper before those of its inline ads, so the list runs
    // from the root wrapper down to the inline ad, as on Android.
    // The same script is often repeated along the chain; running it twice would double count.
    private func copyVerifications(fromWrapper wrapper: VastWrapperAd, toInlineAds inlineAds: [VastAbstractAd]) {
        let wrapperResources = wrapper.verificationParameters.verificationResources
        guard !wrapperResources.isEmpty else {
            return
        }

        for case let inlineAd as VastInlineAd in inlineAds {
            let chain = wrapperResources + inlineAd.verificationParameters.verificationResources
            inlineAd.verificationParameters.verificationResources = Self.uniqueVerifications(chain)
        }
    }

    // Keeps the first of each script, in order, preferring OMID-supported entries over unsupported duplicates.
    private static func uniqueVerifications(_ resources: [VideoVerificationResource]) -> [VideoVerificationResource] {
        var indexByKey = [VerificationKey: Int]()
        var result = [VideoVerificationResource]()
        for resource in resources {
            let key = VerificationKey(resource)
            if let existingIndex = indexByKey[key] {
                if !result[existingIndex].supportsOMID && resource.supportsOMID {
                    result[existingIndex] = resource
                }
            } else {
                indexByKey[key] = result.count
                result.append(resource)
            }
        }
        return result
    }

    // Matches what OM SDK gets: without a vendor or parameters, the script is loaded by its URL only.
    private struct VerificationKey: Hashable {
        let url: String?
        let vendorKey: String?
        let params: String?

        init(_ resource: VideoVerificationResource) {
            url = resource.url

            if let vendorKey = resource.vendorKey, !vendorKey.isEmpty, let params = resource.params, !params.isEmpty {
                self.vendorKey = vendorKey
                self.params = params
            } else {
                vendorKey = nil
                params = nil
            }
        }
    }

    private func copyTracking(fromWrapper wrapper: VastWrapperAd, toInlineAds inlineAds: [VastAbstractAd]) {

        //////////////////////////////////////////////////////////////////////////////////////////////////////////////
        // We assume that Creatives on Wrapper elements are essentially "fake" and only contain additional tracking
        // information for ads in the child response.
        // We also assume that they can occasionally contain the companion ad creative for ads in the child response,
        // but we don't support that feature.
        //
        // This seems to be a safe assumption of industry practices based on some googling of criticism of the VAST spec:
        // https://www.aerserv.com/vast-wrapper-problems/
        //
        // And IAB's own statements on how Wrapper creatives work:
        // https://www.iab.com/wp-content/uploads/2015/06/VASTv3_0.pdf
        // Which reads:
        //
        //  Since a Wrapper redirects the video player to another server for the Ad, including creative in the
        //  Wrapper is optional. In some cases, the Companion creative for an Ad may be included with resource
        //  files in the Wrapper, while redirecting the video player to another server for the Inline Linear or
        //  NonLinear portion of the Ad.
        //
        //  Creative elements in a Wrapper are typically used to collect tracking information on the InLine creative
        //  that are served subsequent to the Wrapper. If the <Creatives> element is included in the Wrapper,
        //  one or more <Creative> elements may be included (but is not required; an empty <Creatives>
        //  element is acceptable). At most, each <Creative> element may contain one of: <Linear>,
        //  <NonLinearAds>, or <CompanionAds>.
        //
        //  Wrapper creative differ from InLine creative. The following sections describe each in detail.
        //////////////////////////////////////////////////////////////////////////////////////////////////////////////

        // Copy tracking info from this wrapper onto its inline ads.
        for case let inlineAd as VastInlineAd in inlineAds {

            // Walk the creatives on the wrapper
            for wrapperCreative in wrapper.creatives {

                // If the inline ad has any "real" creatives of the same type as the "fake" creatives on the wrapper,
                // copy the "fake" creative's tracking info onto the "real" creative.
                for inlineAdCreative in inlineAd.creatives {

                    if let inlineLinear = inlineAdCreative as? VastCreativeLinear,
                       let wrapperLinear = wrapperCreative as? VastCreativeLinear {
                        inlineLinear.clickTrackingURIs.append(contentsOf: Array(wrapperLinear.clickTrackingURIs))
                        inlineLinear.vastTrackingEvents.addTrackingEvents(wrapperLinear.vastTrackingEvents)

                        // An InLine ad without a ClickThrough takes the one of the closest Wrapper that has one
                        // (VAST 4.3, section 2.3.5.2). Nested Wrappers are flattened first, so a ClickThrough
                        // copied here is never replaced by one from a Wrapper further away.
                        if inlineLinear.clickThroughURI?.isEmpty ?? true,
                           let wrapperClickThrough = wrapperLinear.clickThroughURI, !wrapperClickThrough.isEmpty {
                            inlineLinear.clickThroughURI = wrapperClickThrough
                        }
                    } else if let inlineNonLinearAds = inlineAdCreative as? VastCreativeNonLinearAds,
                              let wrapperNonLinearAds = wrapperCreative as? VastCreativeNonLinearAds {
                        inlineNonLinearAds.copyTracking(fromNonLinearAds: wrapperNonLinearAds)
                    } else if let inlineCompanionAds = inlineAdCreative as? VastCreativeCompanionAds,
                              let wrapperCompanionAds = wrapperCreative as? VastCreativeCompanionAds {
                        inlineCompanionAds.copyTracking(fromCompanionAds: wrapperCompanionAds)
                    }
                }
            }

            inlineAd.impressionURIs.append(contentsOf: Array(wrapper.impressionURIs))
            inlineAd.errorURIs.append(contentsOf: Array(wrapper.errorURIs))
        }
    }
}
