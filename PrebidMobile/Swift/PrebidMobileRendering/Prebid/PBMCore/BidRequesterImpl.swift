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
import UIKit

class BidRequesterImpl: NSObject, BidRequester {

    private typealias Completion = (BidResponse?, Error?) -> Void

    /// Time on top of the request timeouts before a bid request that has not finished is reported
    /// as timed out. See `requestDeadline(forTimeout:)`.
    static let requestDeadlineMargin: TimeInterval = 1

    private let connection: PrebidServerConnectionProtocol
    private let sdkConfiguration: Prebid
    private let targeting: Targeting
    private let adUnitConfiguration: AdUnitConfig

    private let completionLock = NSLock()
    /// The request in flight. Its ID tells its own network callback and deadline apart from those
    /// of an earlier request that the deadline already completed.
    private var pendingRequest: (id: UInt, completion: Completion)?
    private var lastRequestID: UInt = 0

    required init(
        connection: PrebidServerConnectionProtocol,
        sdkConfiguration: Prebid,
        targeting: Targeting,
        adUnitConfiguration: AdUnitConfig
    ) {
        self.connection = connection
        self.sdkConfiguration = sdkConfiguration
        self.targeting = targeting
        self.adUnitConfiguration = adUnitConfiguration
        super.init()
    }

    func requestBids(completion: @escaping (BidResponse?, Error?) -> Void) {
        UserAgentService.shared.fetchUserAgent { [weak self] _ in
            self?.makeRequest(completion: completion)
        }
    }

    // swiftlint:disable:next cyclomatic_complexity
    private func makeRequest(completion: @escaping Completion) {
        if let setupError = findErrorInSettings() {
            completion(nil, setupError)
            return
        }

        guard let requestID = startRequest(completion) else {
            completion(nil, PBMError.requestInProgress())
            return
        }

        let requestString = rtbRequest()

        let requestServerURL: String
        do {
            requestServerURL = try Host.shared.getHostURL()
        } catch {
            // Release the completion stored above, or every later request on this
            // instance fails with requestInProgress
            _ = takeCompletion(of: requestID)
            completion(nil, error)
            return
        }

        // `timeoutMillisDynamic` is stored in milliseconds (same unit as `timeoutMillis`),
        // so it must be converted to seconds before being used as a TimeInterval.
        let postTimeout: TimeInterval
        if let dynamicTimeout = sdkConfiguration.timeoutMillisDynamic {
            postTimeout = dynamicTimeout.doubleValue / 1000.0
        } else {
            postTimeout = TimeInterval(sdkConfiguration.timeoutMillis) / 1000.0
        }

        let rtbRequestData = requestString?.data(using: .utf8)

        let requestDeadline = Self.requestDeadline(forTimeout: postTimeout)
        DispatchQueue.global().asyncAfter(deadline: .now() + requestDeadline) { [weak self] in
            self?.completeTimedOutRequest(requestID, deadline: requestDeadline, requestServerURL: requestServerURL)
        }

        let requestDate = Date()
        connection.post(requestServerURL, data: rtbRequestData, timeout: postTimeout) { [weak self] serverResponse in
            guard let self else { return }

            // Fix for GitHub Issue #1195: Thread-safe completion handling
            // Protect against duplicate callback invocations (redirects, retries, network bugs)
            guard let completion = self.takeCompletion(of: requestID) else {
                // Completion already called: a duplicate callback, or a response after the request deadline
                Log.info("WARNING: Ignoring a network callback for a bid request that has already completed. It is a duplicate callback or arrived after the request deadline. Thread: \(Thread.current)")
                return
            }

            if serverResponse.statusCode == 204 {
                completion(nil, PBMError.blankResponse())
                return
            }

            if let error = serverResponse.error {
                Log.info("Bid Request Error: \(error.localizedDescription)")
                completion(nil, error)
                return
            }

            Log.info("Bid Response: \(String(data: serverResponse.rawData ?? Data(), encoding: .utf8) ?? "")")

            var bidResponse: BidResponse?
            var transformationError: Error?
            do {
                bidResponse = try BidResponseTransformer.transform(serverResponse)
            } catch {
                transformationError = error
            }

            if let bidResponse {
                // filterOutUncachedBids applies to Original API only. Rendering API renders
                // creatives directly from the bid's own markup and never depends on Prebid
                // Cache to display an ad, so a cache failure there is not a demand failure.
                if self.sdkConfiguration.filterOutUncachedBids
                    && self.adUnitConfiguration.adConfiguration.isOriginalAPI {
                    let bidCount = bidResponse.allBids?.count ?? 0
                    let removedBids = bidResponse.removeBidsWithoutSuccessfulCache()
                    if removedBids > 0 {
                        Log.warn("Ignored \(removedBids) bids without successful Prebid Cache entries.")
                    }
                    if bidResponse.topBidWasFiltered {
                        Log.warn("Top bid was filtered due to failed Prebid Cache entry; promoted next best cached bid.")
                    }
                    if bidResponse.winningBid == nil {
                        let error = bidCount > 0 && bidCount == removedBids ? PBMError.noCachedBids() : PBMError.noWinningBid()
                        completion(nil, error)
                        Prebid.shared.callEventDelegateAsync_prebidBidRequestDidFinishWith(
                            requestData: rtbRequestData,
                            responseData: serverResponse.rawData
                        )
                        return
                    }
                }

                self.setMissingBannerSizes(in: bidResponse)
                self.updateTimeouts(from: bidResponse, requestDate: requestDate, requestServerURL: requestServerURL)
                self.applyPassthroughSDKConfiguration(from: bidResponse)
            }

            completion(bidResponse, transformationError)
            Prebid.shared.callEventDelegateAsync_prebidBidRequestDidFinishWith(
                requestData: rtbRequestData,
                responseData: serverResponse.rawData
            )
        }
    }

    /// Some bidders leave out `w` and `h`. A rendered banner takes its frame from the bid, so without
    /// a size the creative would load, and count an impression, in a view that nobody can see.
    private func setMissingBannerSizes(in bidResponse: BidResponse) {
        let adConfiguration = adUnitConfiguration.adConfiguration
        let adSize = adUnitConfiguration.adSize
        guard !adConfiguration.isOriginalAPI, !adConfiguration.presentAsInterstitial, adSize != .zero else {
            return
        }

        for bid in bidResponse.allBids ?? [] where bid.adFormat == .banner && (bid.size.width <= 0 || bid.size.height <= 0) {
            Log.warn("The bid has no size. Using the ad unit size \(adSize).")
            bid.bid.w = NSNumber(value: Double(adSize.width))
            bid.bid.h = NSNumber(value: Double(adSize.height))
        }
    }

    private func updateTimeouts(from bidResponse: BidResponse, requestDate: Date, requestServerURL: String) {
        guard let tmaxrequest = bidResponse.tmaxrequest else {
            return
        }

        let bidResponseTimeout = tmaxrequest.doubleValue / 1000.0
        let remoteTimeout = Date().timeIntervalSince(requestDate) + bidResponseTimeout + 0.2
        let currentServerURL = try? Host.shared.getHostURL()
        if sdkConfiguration.timeoutMillisDynamic == nil && currentServerURL == requestServerURL {
            let appTimeout = TimeInterval(sdkConfiguration.timeoutMillis) / 1000.0
            let updatedTimeout = min(remoteTimeout, appTimeout)
            // `timeoutMillisDynamic` must be stored in milliseconds (same unit as
            // `timeoutMillis`), so convert the seconds-based `updatedTimeout` back to ms.
            sdkConfiguration.timeoutMillisDynamic = NSNumber(value: updatedTimeout * 1000.0)
            sdkConfiguration.timeoutUpdated = true
        }
    }

    private func applyPassthroughSDKConfiguration(from bidResponse: BidResponse) {
        let passthrough = bidResponse.ext?.extPrebid?.passthrough?.first { $0.type == "prebidmobilesdk" }
        guard let pbsSDKConfig = passthrough?.sdkConfiguration else {
            return
        }

        if let cftBanner = pbsSDKConfig.cftBanner {
            Prebid.shared.creativeFactoryTimeout = cftBanner.doubleValue
        }

        if let cftPreRender = pbsSDKConfig.cftPreRender {
            Prebid.shared.creativeFactoryTimeoutPreRenderContent = cftPreRender.doubleValue
        }
    }

    private func rtbRequest() -> String? {
        let prebidParamsBuilder = PrebidParameterBuilder(
            adConfiguration: adUnitConfiguration,
            sdkConfiguration: sdkConfiguration,
            targeting: targeting,
            userAgentService: connection.userAgentService
        )

        let params = ParameterBuilderService.buildParamsDict(
            with: adUnitConfiguration.adConfiguration,
            extraParameterBuilders: [prebidParamsBuilder]
        )

        return params["openrtb"]
    }

    private func findErrorInSettings() -> NSError? {
        if adUnitConfiguration.adSize != .zero && isInvalidSize(adUnitConfiguration.adSize) {
            return PBMError.prebidInvalidSize()
        }
        if let additionalSizes = adUnitConfiguration.additionalSizes,
           additionalSizes.contains(where: isInvalidSize) {
            return PBMError.prebidInvalidSize()
        }
        if isInvalidID(adUnitConfiguration.configId) {
            return PBMError.prebidInvalidConfigId()
        }
        if isInvalidID(sdkConfiguration.prebidServerAccountId) {
            return PBMError.prebidInvalidAccountId()
        }
        return nil
    }

    private func isInvalidSize(_ size: CGSize) -> Bool {
        size.width < 0 || size.height < 0
    }

    private func isInvalidID(_ idString: String) -> Bool {
        idString.trimmingCharacters(in: .whitespaces).isEmpty
    }

    // MARK: - Request deadline

    /// The longest a bid request may take before it is reported as timed out, so that its
    /// completion is always called.
    ///
    /// The URLSession timeout restarts whenever data arrives. It ends a request that stops
    /// responding, a redirect included, but not one whose response keeps arriving slowly. The
    /// deadline allows one timeout to connect and one to read the response, plus a margin, so a
    /// request that the server answers within the timeout finishes well before it.
    static func requestDeadline(forTimeout timeout: TimeInterval) -> TimeInterval {
        2 * timeout + requestDeadlineMargin
    }

    private func completeTimedOutRequest(_ requestID: UInt, deadline: TimeInterval, requestServerURL: String) {
        guard let completion = takeCompletion(of: requestID) else {
            return
        }

        let message = "The bid request did not finish within \(Int(deadline * 1000)) ms."
        Log.warn("\(message) It is reported as timed out, and its response, if one arrives, is ignored.")

        // The error URLSession reports when a request times out, so callers handle both alike.
        completion(nil, NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut, userInfo: [
            NSLocalizedDescriptionKey: message,
            NSURLErrorFailingURLStringErrorKey: requestServerURL
        ]))
    }

    // MARK: - Completion storage

    /// Stores the completion of a new request and returns the request's ID, or returns `nil`
    /// without storing it when another request is in flight.
    private func startRequest(_ completion: @escaping Completion) -> UInt? {
        completionLock.lock()
        defer { completionLock.unlock() }

        guard pendingRequest == nil else {
            return nil
        }

        lastRequestID &+= 1
        pendingRequest = (lastRequestID, completion)
        return lastRequestID
    }

    /// Returns the completion of the request with this ID, once. Returns `nil` when that request
    /// has already completed.
    private func takeCompletion(of requestID: UInt) -> Completion? {
        completionLock.lock()
        defer { completionLock.unlock() }

        guard let pendingRequest, pendingRequest.id == requestID else {
            return nil
        }

        self.pendingRequest = nil
        return pendingRequest.completion
    }
}
