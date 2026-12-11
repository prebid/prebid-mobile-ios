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

import AVFoundation
import XCTest
@_spi(PBMInternal) @testable import PrebidMobile

// The VAST `closeLinear` URLs are requested when the viewer closes the video, also after it completed
// (VAST 4.3, section 3.14.1), and when the viewer closes the end card that follows it (section 3.13).
class VastCloseLinearTrackingTests: XCTestCase {

    private let closeLinearURL = "https://example.com/closeLinear"
    private var requestedURLs: [String] = []

    override func setUp() {
        super.setUp()
        requestedURLs = []
    }

    func testClosingTheVideoAfterItCompletedRequestsCloseLinear() throws {
        let creativeModel = makeModel(isInterstitialAd: true, expectedRequestCount: 1)
        creativeModel.displayDurationInSeconds = 30

        let videoCreative = VideoCreative(creativeModel: creativeModel,
                                          transaction: UtilitiesForTesting.createEmptyTransaction(),
                                          videoData: nil)
        let videoView = try XCTUnwrap(videoCreative.videoView)
        let videoURL = URL(fileURLWithPath: UtilitiesForTesting.testBundle().bundlePath).appendingPathComponent("small.mp4")
        videoView.avPlayer = StoppedPlayer(item: AVPlayerItem(url: videoURL))
        // `VideoView.deinit` removes observers from its player that this test never added.
        defer { videoView.avPlayer = nil }

        videoView.handleDidPlayToEndTime()
        XCTAssertEqual(requestedURLs, [])

        // The viewer closes the interstitial.
        videoCreative.modalManagerDidFinishPop(nil)

        XCTAssertEqual(requestedURLs, [closeLinearURL])
    }

    func testClosingTheEndCardRequestsCloseLinear() {
        let creativeModel = makeModel(isInterstitialAd: true, expectedRequestCount: 1)
        creativeModel.isCompanionAd = true
        let endCard = HTMLCreative(creativeModel: creativeModel, transaction: UtilitiesForTesting.createEmptyTransaction())

        endCard.modalManagerDidFinishPop(nil)

        XCTAssertEqual(requestedURLs, [closeLinearURL])
    }

    // An end card in a banner closes no ad: its modal state is a clickthrough or an MRAID expansion.
    func testEndCardOfABannerRequestsNothingWhenAModalStateCloses() {
        let creativeModel = makeModel(isInterstitialAd: false, expectedRequestCount: 0)
        creativeModel.isCompanionAd = true
        let endCard = HTMLCreative(creativeModel: creativeModel, transaction: UtilitiesForTesting.createEmptyTransaction())

        endCard.modalManagerDidFinishPop(nil)

        XCTAssertEqual(requestedURLs, [])
    }

    // MARK: - Helpers

    // A creative model whose tracker records the URLs it requests and fails the test on any request after
    // the expected number.
    private func makeModel(isInterstitialAd: Bool, expectedRequestCount: Int) -> CreativeModel {
        let recordRequest: MockServerConnection.FireAndForgetHandler = { [weak self] url in
            self?.requestedURLs.append(url)
        }
        let connection = MockServerConnection(onFireAndForget: Array(repeating: recordRequest, count: expectedRequestCount))

        let adConfiguration = AdConfiguration()
        adConfiguration.isInterstitialAd = isInterstitialAd

        let creativeModel = CreativeModel(adConfiguration: adConfiguration)
        creativeModel.trackingURLs[TrackingEvent.closeLinear.description] = [closeLinearURL]
        creativeModel.eventTracker = AdModelEventTracker(creativeModel: creativeModel, serverConnection: connection)
        return creativeModel
    }
}

// A player that never plays: `VideoView` only needs one to report the close.
private final class StoppedPlayer: AVPlayer {
    private let item: AVPlayerItem

    init(item: AVPlayerItem) {
        self.item = item
        super.init()
    }

    override var currentItem: AVPlayerItem? { item }
}
