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

// ObjC name preserved so the runtime class name stays stable; no ObjC caller remains.
class VastAdsBuilder: NSObject {

    // Replaces the ObjC `PBMVastAdsBuilderCompletionBlock` typedef.
    typealias Completion = ([VastAbstractAd]?, Error?) -> Void

    // Replaces the ObjC `PBMVastAdsBuilderWrapperCompletionBlock` typedef (private to the .m).
    private typealias WrapperCompletion = (Error?) -> Void

    private static let builderFailedMessage = "VAST error: the ads builder is failed"

    private let dispatchQueue = DispatchQueue(label: "PBMVastLoaderQueue")
    private let serverConnection: PrebidServerConnectionProtocol
    private let maximumWrapperDepth = 5     // Per VAST 4.0 spec section 2.3.4.1
    private var rootResponse: VastResponse?
    private var wrappersReportedForLimit = Set<ObjectIdentifier>()     // Guarded by `dispatchQueue`

    // MARK: - Initialization

    init(connection serverConnection: PrebidServerConnectionProtocol) {
        self.serverConnection = serverConnection
        super.init()
    }

    // MARK: - Public

    func buildAds(_ data: Data, completion completionBlock: @escaping Completion) {
        buildAds(data, wrapperAd: nil) { [weak self] error in
            guard let self else {
                completionBlock(nil, PBMError.error(description: Self.builderFailedMessage, statusCode: .undefined))
                return
            }

            if let error {
                completionBlock(nil, error)
                return
            }

            do {
                completionBlock(try self.extractAds(), nil)
            } catch {
                completionBlock(nil, error)
            }
        }
    }

    /// Returns true when `vastResponse` yields no ad, and reports 303 on the way.
    ///
    /// A response yields no ad when it has no ads, or when one of its Wrappers leads to a response that yields
    /// no ad. Every such Wrapper and response reports 303 to its Error URIs, once, from the empty response up.
    /// A Wrapper with `fallbackOnNoAd` is removed instead, so the response falls back on its other ads
    /// (VAST 4.3, section 3.19) and does not report, unless no ad is left. In a response limited to one ad,
    /// the Wrapper is replaced with the InLine ad kept aside for it.
    func checkHasNoAdsAndFireURIs(vastResponse: VastResponse) -> Bool {

        var hasNoAds = vastResponse.vastAbstractAds.isEmpty

        for case let wrapper as VastWrapperAd in vastResponse.vastAbstractAds {

            guard let wrappedResponse = wrapper.vastResponse else {
                Log.error("No vastResponse on Wrapper")
                continue
            }

            // Every branch is checked, so each empty one is reported.
            guard checkHasNoAdsAndFireURIs(vastResponse: wrappedResponse) else {
                continue
            }

            fireErrorURIs(wrapper.errorURIs, errorCode: .noAdAfterWrappers)

            if wrapper.fallbackOnNoAd {
                vastResponse.vastAbstractAds.removeAll { $0 === wrapper }
                if let fallbackAd = wrapper.fallbackAd {
                    vastResponse.vastAbstractAds.append(fallbackAd)
                }
                hasNoAds = hasNoAds || vastResponse.vastAbstractAds.isEmpty
            } else {
                hasNoAds = true
            }
        }

        if hasNoAds {
            fireErrorURIs(vastResponse.noAdsResponseURIs, errorCode: .noAdAfterWrappers)
        }

        return hasNoAds
    }

    // MARK: - Private

    private func buildAds(_ data: Data, wrapperAd: VastWrapperAd?, completion completionBlock: @escaping WrapperCompletion) {

        if failIfWrapperLimitReached(at: wrapperAd, completion: completionBlock) {
            return
        }

        let parser = VastParser()
        guard let parsedResponse = parser.parseAdsResponse(data) else {
            let vastString = String(data: data, encoding: .utf8) ?? "(null)"
            let message = "VAST Parsing failed. XML was:  \(vastString)"
            completionBlock(PBMError.error(description: message, statusCode: .undefined))
            return
        }

        handleResponse(parsedResponse, forWrapperAd: wrapperAd, completion: completionBlock)
    }

    private func requestAds(_ vastURL: String?, forWrapperAd wrapperAd: VastWrapperAd, completion: @escaping WrapperCompletion) {

        // `self` is captured strongly by this callback, as in the ObjC (only the blocks around it were weakified).
        serverConnection.get(vastURL, timeout: PrebidConstants.CONNECTION_TIMEOUT_DEFAULT) { serverResponse in
            if let error = serverResponse.error {
                completion(error)
                return
            }

            if serverResponse.statusCode == 204 {
                // HTTP 204 (No Content) is a VAST response without ads, as an empty `<VAST/>` is:
                // the Wrapper limit is checked first, then 303 is reported and `fallbackOnNoAd` applies.
                Log.debug("VAST Wrapper request answered with HTTP 204, no ads")
                if self.failIfWrapperLimitReached(at: wrapperAd, completion: completion) {
                    return
                }
                self.handleResponse(VastResponse(), forWrapperAd: wrapperAd, completion: completion)
                return
            }

            if serverResponse.statusCode != 200 {
                // The status code is an arbitrary HTTP value, not a `PBMErrorCode`, so
                // it goes through the raw-`Int` initializer.
                completion(PBMError(message: "Server responded with status code \(serverResponse.statusCode)",
                                    code: serverResponse.statusCode))
                return
            }

            // A nil `rawData` used to reach the nonnull ObjC parameter; empty data fails to parse the same way.
            self.buildAds(serverResponse.rawData ?? Data(), wrapperAd: wrapperAd, completion: completion)
        }
    }

    private func handleResponse(_ response: VastResponse, forWrapperAd wrapperAd: VastWrapperAd?, completion completionBlock: @escaping WrapperCompletion) {

        if let wrapperAd {
            // Link the response to the Wrapper that requested it
            wrapperAd.vastResponse = response
            response.parentWrapper = wrapperAd

            // If the parent asked us not to follow wrappers, remove any wrappers we find in the response.
            // This runs first, so a response limited to one ad keeps an InLine ad instead of a Wrapper
            // that would be dropped (VAST 4.3, section 3.19).
            if !wrapperAd.followAdditionalWrappers {
                response.vastAbstractAds = response.vastAbstractAds.filter { !($0 is VastWrapperAd) }
            }

            // If multiple ads are disabled, drop everything but the first ad with a sequence of 0.
            if !wrapperAd.allowMultipleAds {
                let standaloneAds = response.vastAbstractAds.filter { $0.sequence == 0 }
                if let firstAd = standaloneAds.first {
                    response.vastAbstractAds = [firstAd]

                    // A Wrapper with `fallbackOnNoAd` falls back on another stand-alone ad (VAST 4.3, section 3.19),
                    // so the first InLine one is kept aside for the no-ad check.
                    if let fallbackWrapper = firstAd as? VastWrapperAd, fallbackWrapper.fallbackOnNoAd {
                        fallbackWrapper.fallbackAd = standaloneAds.first { $0 is VastInlineAd }
                    }
                }
            }

            // Copy parent's allowMultipleAds setting to child wrappers
            for case let wrapper as VastWrapperAd in response.vastAbstractAds {
                wrapper.allowMultipleAds = wrapperAd.allowMultipleAds
            }
        } else {
            // If parentWrapper is nil, this is the root response.
            rootResponse = response
        }

        let wrappers = response.vastAbstractAds.compactMap { $0 as? VastWrapperAd }
        guard !wrappers.isEmpty else {
            completionBlock(nil)
            return
        }

        // Each response completes once, after all child wrappers complete or the first one fails.
        var pendingWrappers = wrappers.count
        var didComplete = false
        for wrapper in wrappers {
            wrapper.depth = (wrapperAd?.depth ?? 0) + 1
            requestAds(wrapper.vastURI, forWrapperAd: wrapper) { error in
                let shouldComplete = self.dispatchQueue.sync {
                    guard !didComplete else { return false }
                    pendingWrappers -= 1
                    didComplete = error != nil || pendingWrappers == 0
                    return didComplete
                }
                if shouldComplete {
                    completionBlock(error)
                }
            }
        }
    }

    // Fails the load when the response for `wrapperAd` would be nested deeper than the Wrapper limit.
    // Returns true when the limit was reached, after the Error URIs are requested and `completionBlock` is called.
    private func failIfWrapperLimitReached(at wrapperAd: VastWrapperAd?, completion completionBlock: WrapperCompletion) -> Bool {
        guard let wrapperAd, wrapperAd.depth > maximumWrapperDepth else {
            return false
        }

        reportWrapperLimit(from: wrapperAd)
        let error = PBMError.error(
            description: "Wrapper limit reached, as defined by the video player. Too many Wrapper responses have been received with no InLine response.",
            statusCode: .undefined
        )
        completionBlock(error)
        return true
    }

    // Reports 302 to every Wrapper in the chain that reached the limit (VAST 4.3, section 2.3.5.1).
    // Sibling chains can reach the limit too and share the Wrappers above them, so each Wrapper is reported once.
    private func reportWrapperLimit(from wrapperAd: VastWrapperAd) {
        var wrappersToReport = [VastWrapperAd]()
        dispatchQueue.sync {
            var wrapper: VastWrapperAd? = wrapperAd
            while let current = wrapper, wrappersReportedForLimit.insert(ObjectIdentifier(current)).inserted {
                wrappersToReport.append(current)
                wrapper = current.ownerResponse?.parentWrapper
            }
        }

        for wrapper in wrappersToReport {
            fireErrorURIs(wrapper.errorURIs, errorCode: .wrapperLimitReached)
        }
    }

    private func fireErrorURIs(_ errorURIs: [String], errorCode: VastErrorCode) {
        for errorURI in errorURIs where !errorURI.isEmpty {
            serverConnection.fireAndForget(errorCode.replacingMacro(in: errorURI))
        }
    }

    private func hasValidMedia(_ ads: [VastAbstractAd]) -> Bool {
        for case let ad as VastInlineAd in ads where ad.playableLinearCreative() != nil {
            return true
        }
        return false
    }

    // Matches `+[PBMError createError:description:statusCode:]`, which logged the error it created.
    private static func error(description: String, statusCode: PBMErrorCode) -> PBMError {
        let error = PBMError.error(description: description, statusCode: statusCode)
        Log.error("\(error)")
        return error
    }

    private func extractAds() throws -> [VastAbstractAd] {
        guard let rootResponse else {
            throw Self.error(description: "No Root Response", statusCode: .fileNotFound)
        }

        // check for ads & media and fire appropriate URIs
        if checkHasNoAdsAndFireURIs(vastResponse: rootResponse) {
            throw Self.error(description: "One or more responses had no ads", statusCode: .generalLinear)
        }

        let ads = try rootResponse.flattenResponse()

        if !hasValidMedia(ads) {
            throw Self.error(description: "No Valid Media", statusCode: .fileNotFound)
        }

        return ads
    }
}
