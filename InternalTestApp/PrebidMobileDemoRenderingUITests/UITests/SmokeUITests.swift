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

/// Loads one ad of each format and ad server from Prebid Server and checks that it is shown.
/// `scripts/testInternalTestApp.sh --smoke-ui` runs this class on `bump-to` branches and with the
/// `run-full-tests` label.
class SmokeUITests: BaseUITestCase {

    override func setUp() {
        super.setUp()

        disableGDPRIfNeeded()
    }

    // MARK: - Banner

    func testInAppBanner() {
        openExample("Banner 320x50 (In-App)", loaded: "adViewDidReceiveAd", failed: "adViewDidFailToLoadAd")
        expectWebView()
    }

    func testInAppBannerCustomRenderer() {
        openExample("Banner 320x50 (In-App, Custom Renderer)",
                    loaded: "adViewDidReceiveAd", failed: "adViewDidFailToLoadAd")
        expectText("Custom Renderer")
    }

    func testInAppBannerExtendedIdProvider() {
        openExample("Banner 320x50 (In-App, Extended ID Provider)",
                    loaded: "adViewDidReceiveAd", failed: "adViewDidFailToLoadAd")
        expectWebView()

        let eidSources = app.staticTexts["eidSourcesLabel"]
        XCTAssert(eidSources.waitForExistence(timeout: 5), "The EID sources are not displayed")
        XCTAssert(eidSources.label.contains("sample-id-provider.example"),
                  "The bid request has no ID from the provider: \(eidSources.label)")
    }

    func testGAMOriginalBanner() {
        openExample("Banner 320x50 (GAM Original) [OK, PUC]",
                    loaded: "bannerViewDidReceiveAd", failed: "bannerViewDidFailToReceiveAd")
        expectWebView()
        expectText("Test mode")
    }

    func testGAMBanner() {
        openExample("Banner 320x50 (GAM) [OK, AppEvent]", loaded: "adViewDidReceiveAd", failed: "adViewDidFailToLoadAd")
        expectWebView()
    }

    func testAdMobBanner() {
        openExample("Banner 320x50 (AdMob) [OK, OXB Adapter]", loaded: "adViewDidLoadAd", failed: "adViewDidFail")
        expectWebView()
    }

    // MARK: - Interstitial

    func testInAppInterstitial() {
        openExample("Display Interstitial 320x480 (In-App)",
                    loaded: "interstitialDidReceiveAd", failed: "interstitialDidFailToReceiveAd")
        show()
        expectWebView()
        expectButton("PBMCloseButton")
    }

    func testInAppInterstitialCustomRenderer() {
        openExample("Display Interstitial 320x480 (In-App, Custom Renderer)",
                    loaded: "interstitialDidReceiveAd", failed: "interstitialDidFailToReceiveAd")
        show()
        expectText("Custom Renderer")
    }

    func testGAMOriginalInterstitial() {
        openExample("Display Interstitial 320x480 (GAM Original) [OK, PUC]")
        show()
        expectWebView()
        expectButton("Close Advertisement")
    }

    func testGAMInterstitial() {
        openExample("Display Interstitial 320x480 (GAM) [OK, AppEvent]",
                    loaded: "interstitialDidReceiveAd", failed: "interstitialDidFailToReceiveAd")
        show()
        expectWebView()
        expectButton("PBMCloseButton")
    }

    func testAdMobInterstitial() {
        openExample("Display Interstitial 320x480 (AdMob) [OK, OXB Adapter]",
                    loaded: "adDidReceiveButton", failed: "adDidFailToReceiveButton")
        show()
        expectWebView()
        expectButton("PBMCloseButton")
    }

    // MARK: - Multiformat

    func testGAMOriginalMultiformatInAppNative() {
        // The example picks the banner, video or native config at random.
        openExample("Multiformat (Banner + Video + In-App Native) (GAM Original)")

        let configId = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Config ID: '")).firstMatch
        XCTAssert(configId.waitForExistence(timeout: 5), "The config ID is not displayed")

        if configId.label.contains("native") {
            waitForEvent("adLoaderDidReceiveCustomNativeAd", failed: "adLoaderDidFailToReceiveAd")
            expectNativeTitle()
        } else {
            waitForEvent("bannerViewDidReceiveAd", failed: "adLoaderDidFailToReceiveAd")
            expectWebView()
        }
    }

    func testGAMOriginalMultiformatNativeStyles() {
        openExample("Multiformat (Banner + Video + Native Styles) (GAM Original)",
                    loaded: "bannerViewDidReceiveAd", failed: "bannerViewDidFailToReceiveAd")
        expectWebView()
    }

    // MARK: - Native

    func testInAppNative() {
        openExample("Native Ad (In-App)", loaded: "getNativeAd success", failed: "getNativeAd failed", suffix: "")
        expectNativeTitle()
    }

    func testGAMOriginalNative() {
        openExample("Native In-App (GAM Original) [OK]", loaded: "nativeAdLoaded", failed: "nativeAdNotFound")
        expectNativeTitle()
    }

    func testGAMNative() {
        openExample("Native Ad Unified Ad (GAM) [OK, NativeAd]",
                    loaded: "onNativeAdLoaded", failed: "onNativeAdInvalid")
        expectNativeTitle()
    }

    func testAdMobNative() {
        openExample("Native Ad (AdMob) [OK, OXB Adapter]",
                    loaded: "adLoaderDidReceiveAdButton", failed: "adLoaderDidFailToReceiveAdWithErrorButton")
        expectNativeTitle()
    }

    // MARK: - Video banner

    func testInAppVideoBanner() {
        openExample("Video Outstream (In-App)", loaded: "adViewDidReceiveAd", failed: "adViewDidFailToLoadAd")
        expectVideo()
    }

    func testGAMOriginalVideoBanner() {
        openExample("Video Outstream (GAM Original) [OK, PUC]",
                    loaded: "bannerViewDidReceiveAd", failed: "bannerViewDidFailToReceiveAd")
        expectWebView()
    }

    func testGAMVideoBanner() {
        openExample("Video Outstream (GAM) [OK, AppEvent]", loaded: "adViewDidReceiveAd", failed: "adViewDidFailToLoadAd")
        expectVideo()
    }

    func testAdMobVideoBanner() {
        openExample("Video Outstream (AdMob) [OK, OXB Adapter]", loaded: "adViewDidLoadAd", failed: "adViewDidFail")
        expectVideo()
    }

    // MARK: - Video interstitial

    func testInAppVideoInterstitial() {
        openExample("Video Interstitial 320x480 (In-App)",
                    loaded: "interstitialDidReceiveAd", failed: "interstitialDidFailToReceiveAd")
        show()
        expectVideoInterstitial()
    }

    func testGAMVideoInterstitial() {
        openExample("Video Interstitial 320x480 (GAM) [OK, AppEvent]",
                    loaded: "interstitialDidReceiveAd", failed: "interstitialDidFailToReceiveAd")
        show()
        expectVideoInterstitial()
    }

    func testAdMobVideoInterstitial() {
        openExample("Video Interstitial 320x480 (AdMob) [OK, OXB Adapter]",
                    loaded: "adDidReceiveButton", failed: "adDidFailToReceiveButton")
        show()
        expectVideoInterstitial()
    }

    // MARK: - Helpers

    /// Ads come from Prebid Server and the ad servers, so loading waits longer than the other UI tests.
    private let loadTimeout: TimeInterval = 30

    /// Opens the example and, if `loaded` is given, waits until it reports that event. The examples
    /// list each event as a button that becomes enabled when the event happens.
    private func openExample(_ title: String,
                             loaded: String? = nil,
                             failed: String? = nil,
                             suffix: String = " called",
                             file: StaticString = #file,
                             line: UInt = #line) {
        navigateToExamplesSection(file: file, line: line)
        navigateToExample(title, file: file, line: line)

        if let loaded {
            waitForEvent(loaded, failed: failed, suffix: suffix, file: file, line: line)
        }
    }

    private func waitForEvent(_ loaded: String,
                              failed: String?,
                              suffix: String = " called",
                              file: StaticString = #file,
                              line: UInt = #line) {
        waitForEnabled(element: app.buttons[loaded + suffix],
                       failElement: failed.map { app.buttons[$0 + suffix] },
                       waitSeconds: loadTimeout,
                       file: file, line: line)
    }

    private func show(file: StaticString = #file, line: UInt = #line) {
        let showButton = app.buttons["Show"]
        waitForEnabled(element: showButton, waitSeconds: loadTimeout, file: file, line: line)
        showButton.tap()
    }

    private func expectWebView(file: StaticString = #file, line: UInt = #line) {
        XCTAssert(app.webViews.firstMatch.waitForExistence(timeout: 10), "The web view is not displayed",
                  file: file, line: line)
    }

    private func expectVideo(file: StaticString = #file, line: UInt = #line) {
        XCTAssert(app.otherElements["PBMVideoView"].waitForExistence(timeout: 20), "The video is not displayed",
                  file: file, line: line)
    }

    private func expectVideoInterstitial(file: StaticString = #file, line: UInt = #line) {
        expectVideo(file: file, line: line)
        expectButton("Learn More", file: file, line: line)
        expectButton("PBMCloseButton", timeout: 15, file: file, line: line)
    }

    private func expectNativeTitle(file: StaticString = #file, line: UInt = #line) {
        expectText("Prebid (Title)", file: file, line: line)
    }

    private func expectText(_ text: String, file: StaticString = #file, line: UInt = #line) {
        XCTAssert(app.staticTexts[text].waitForExistence(timeout: 10), "`\(text)` is not displayed",
                  file: file, line: line)
    }

    private func expectButton(_ name: String,
                              timeout: TimeInterval = 10,
                              file: StaticString = #file,
                              line: UInt = #line) {
        XCTAssert(app.buttons[name].waitForExistence(timeout: timeout), "The `\(name)` button is not displayed",
                  file: file, line: line)
    }
}
