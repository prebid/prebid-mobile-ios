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

// VAST `progress` URLs are requested once each, when playback reaches their offset.
class VastProgressTrackingTests: XCTestCase {

    private var requestedURLs: [String] = []

    override func setUp() {
        super.setUp()
        requestedURLs = []
    }

    // MARK: - AdModelEventTracker

    func testProgressURLsAreRequestedOnceEachWhenTheirOffsetIsReached() {
        let (creativeModel, tracker) = makeModel(progressTrackingURLs: [
            (offset: 1, url: "https://example.com/progress/1"),
            (offset: 2.5, url: "https://example.com/progress/2.5"),
            (offset: 2.5, url: "https://example.com/progress/2.5-second"),
            (offset: 10, url: "https://example.com/progress/10"),
        ], expectedRequestCount: 4)

        tracker.trackVastProgress(playedTime: 0.5)
        XCTAssertEqual(requestedURLs, [])

        tracker.trackVastProgress(playedTime: 1)
        XCTAssertEqual(requestedURLs, ["https://example.com/progress/1"])

        tracker.trackVastProgress(playedTime: 3)
        tracker.trackVastProgress(playedTime: 3.1)
        XCTAssertEqual(requestedURLs, ["https://example.com/progress/1",
                                       "https://example.com/progress/2.5",
                                       "https://example.com/progress/2.5-second"])

        // Played again from the start: nothing is requested twice.
        tracker.trackVastProgress(playedTime: 0)
        tracker.trackVastProgress(playedTime: 3)
        XCTAssertEqual(requestedURLs.count, 3)

        tracker.trackVastProgress(playedTime: 30)
        XCTAssertEqual(requestedURLs.last, "https://example.com/progress/10")

        withExtendedLifetime(creativeModel) {}
    }

    // `CMTimeGetSeconds` gives NaN for an invalid time.
    func testInvalidPlayedTimeRequestsNothing() {
        let (creativeModel, tracker) = makeModel(progressTrackingURLs: [
            (offset: 0, url: "https://example.com/progress/0"),
        ], expectedRequestCount: 0)

        tracker.trackVastProgress(playedTime: .nan)

        XCTAssertEqual(requestedURLs, [])
        withExtendedLifetime(creativeModel) {}
    }

    // MARK: - VideoView

    // The player's periodic time events report the played time, and the completion reports the time the video
    // played: an offset at the end of the media is reached even when the last periodic time event came before it,
    // and an offset past the end of a media file shorter than `<Duration>` is not.
    func testVideoViewRequestsProgressURLsAsPlaybackAdvancesAndOnComplete() throws {
        // small.mp4 lasts 5.534 s.
        let (creativeModel, _) = makeModel(progressTrackingURLs: [
            (offset: 1, url: "https://example.com/progress/1"),
            (offset: 5.5, url: "https://example.com/progress/5.5"),
            (offset: 20, url: "https://example.com/progress/20"),
        ], expectedRequestCount: 2)
        creativeModel.displayDurationInSeconds = 30

        let videoCreative = VideoCreative(creativeModel: creativeModel,
                                          transaction: UtilitiesForTesting.createEmptyTransaction(),
                                          videoData: nil)
        let videoView = try XCTUnwrap(videoCreative.videoView)

        let videoURL = URL(fileURLWithPath: UtilitiesForTesting.testBundle().bundlePath).appendingPathComponent("small.mp4")
        let player = PlayedTimePlayer(item: AVPlayerItem(url: videoURL))
        videoView.avPlayer = player
        // `VideoView.deinit` removes observers from its player that this test never added.
        defer { videoView.avPlayer = nil }

        player.playedTime = CMTime(seconds: 2, preferredTimescale: 600)
        videoView.handlePeriodicTimeEvent()
        XCTAssertEqual(requestedURLs, ["https://example.com/progress/1"])

        player.playedTime = CMTime(seconds: 5.4, preferredTimescale: 600)
        videoView.handlePeriodicTimeEvent()
        XCTAssertEqual(requestedURLs, ["https://example.com/progress/1"])

        videoView.handleDidPlayToEndTime()
        XCTAssertEqual(requestedURLs, ["https://example.com/progress/1", "https://example.com/progress/5.5"])
    }

    // MARK: - Helpers

    // A creative model whose tracker records the URLs it requests and fails the test on any request after
    // the expected number.
    private func makeModel(progressTrackingURLs: [(offset: TimeInterval, url: String)],
                           expectedRequestCount: Int) -> (CreativeModel, AdModelEventTracker) {
        let recordRequest: MockServerConnection.FireAndForgetHandler = { [weak self] url in
            self?.requestedURLs.append(url)
        }
        let connection = MockServerConnection(onFireAndForget: Array(repeating: recordRequest, count: expectedRequestCount))

        let creativeModel = CreativeModel(adConfiguration: AdConfiguration())
        creativeModel.progressTrackingURLs = progressTrackingURLs
        let tracker = AdModelEventTracker(creativeModel: creativeModel, serverConnection: connection)
        creativeModel.eventTracker = tracker
        return (creativeModel, tracker)
    }
}

// Reports a set played time instead of playing.
private final class PlayedTimePlayer: AVPlayer {
    var playedTime = CMTime.zero
    private let item: AVPlayerItem

    init(item: AVPlayerItem) {
        self.item = item
        super.init()
    }

    override var currentItem: AVPlayerItem? { item }
    override func currentTime() -> CMTime { playedTime }
}
