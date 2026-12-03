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
import GoogleMobileAds
@testable @_spi(PBMInternal) import PrebidMobile
@testable import PrebidMobileAdMobAdapters

// A VAST video with a companion end card reports its display twice: once for the video and again
// when the end card appears. The adapters pass each display on to GMA, so GMA has to see one
// presentation per show.
final class AdMobFullScreenDisplayTest: XCTestCase {

    func testInterstitialAdapterReportsOnePresentationPerShow() {
        let adapter = PrebidAdMobInterstitialAdapter()
        let eventDelegate = RecordingInterstitialAdEventDelegate()
        adapter.completionHandler = { _, _ in eventDelegate }
        let controller = makeLoadedController(for: adapter)

        // The controller holds the adapter weakly.
        withExtendedLifetime(adapter) {
            controller.adDidDisplay()
            controller.adDidDisplay()
        }

        XCTAssertEqual(eventDelegate.willPresentCount, 1)
    }

    func testVideoInterstitialAdapterReportsOnePresentationPerShow() {
        let adapter = PrebidAdMobVideoInterstitialAdapter()
        let eventDelegate = RecordingInterstitialAdEventDelegate()
        adapter.completionHandler = { _, _ in eventDelegate }
        let controller = makeLoadedController(for: adapter)

        // The controller holds the adapter weakly.
        withExtendedLifetime(adapter) {
            controller.adDidDisplay()
            controller.adDidDisplay()
        }

        XCTAssertEqual(eventDelegate.willPresentCount, 1)
    }

    func testRewardedAdapterReportsOnePresentationAndVideoPerShow() {
        let adapter = PrebidAdMobRewardedAdapter()
        let eventDelegate = RecordingRewardedAdEventDelegate()
        adapter.completionHandler = { _, _ in eventDelegate }
        let controller = makeLoadedController(for: adapter)

        // The controller holds the adapter weakly.
        withExtendedLifetime(adapter) {
            controller.adDidDisplay()
            controller.adDidDisplay()
        }

        XCTAssertEqual(eventDelegate.willPresentCount, 1)
        XCTAssertEqual(eventDelegate.didStartVideoCount, 1)
        XCTAssertEqual(eventDelegate.didEndVideoCount, 1)
    }

    // MARK: - Helpers

    /// Builds the controller the adapter renders with and reports the ad loaded, which hands the adapter
    /// its GMA event delegate.
    private func makeLoadedController(
        for adapter: InterstitialControllerLoadingDelegate & InterstitialControllerInteractionDelegate
    ) -> InterstitialController {
        let rawBid = ORTBBid<ORTBBidExt>(bidID: "bid-id", impid: "imp-id", price: 0.1)
        let controller = InterstitialController(bid: Bid(bid: rawBid), configId: "configId")
        controller.loadingDelegate = adapter
        controller.interactionDelegate = adapter
        controller.reportSuccess()
        return controller
    }
}

private class RecordingInterstitialAdEventDelegate: NSObject, GoogleMobileAds.MediationInterstitialAdEventDelegate {
    private(set) var willPresentCount = 0

    func willPresentFullScreenView() {
        willPresentCount += 1
    }

    func reportImpression() {}
    func reportClick() {}
    func didFailToPresentWithError(_ error: Error) {}
    func willDismissFullScreenView() {}
    func didDismissFullScreenView() {}
}

private final class RecordingRewardedAdEventDelegate:
    RecordingInterstitialAdEventDelegate,
    GoogleMobileAds.MediationRewardedAdEventDelegate {

    private(set) var didStartVideoCount = 0
    private(set) var didEndVideoCount = 0

    func didStartVideo() {
        didStartVideoCount += 1
    }

    func didEndVideo() {
        didEndVideoCount += 1
    }

    func didRewardUser() {}
}
