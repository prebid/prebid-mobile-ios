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

import XCTest
@testable import PrebidMobile

class VideoControlsConfigTests: XCTestCase {
    func testDefaultIsMuted() {
        let adConfiguration = VideoControlsConfiguration()
        XCTAssertTrue(adConfiguration.isMuted == false)
    }

    func testDefaultIsMuteControlsDisabled() {
        let adConfiguration = VideoControlsConfiguration()
        XCTAssertTrue(adConfiguration.isSoundButtonVisible == false)
    }

    func testAutoCloseOnCompletion() {
        let adConfiguration = VideoControlsConfiguration()
        XCTAssertTrue(adConfiguration.isAutoCloseOnCompletionEnabled)

        adConfiguration.isAutoCloseOnCompletionEnabled = false
        XCTAssertFalse(adConfiguration.isAutoCloseOnCompletionEnabled)
    }

    func testVideoProgressIndicatorVisibilityOverride() {
        let videoControls = VideoControlsConfiguration()
        XCTAssertNil(videoControls.isVideoProgressIndicatorVisibleOverride, "Unset leaves the ad type's default")
        XCTAssertNil((videoControls.copy() as? VideoControlsConfiguration)?.isVideoProgressIndicatorVisibleOverride)

        videoControls.isVideoProgressIndicatorVisibleOverride = false
        XCTAssertEqual((videoControls.copy() as? VideoControlsConfiguration)?.isVideoProgressIndicatorVisibleOverride, false)

        videoControls.initialize(with: ORTBAdConfiguration())
        XCTAssertEqual(videoControls.isVideoProgressIndicatorVisibleOverride, false,
                       "A bid without the field keeps the app's value")
    }

    func testVideoProgressIndicatorVisibilityFollowsTheAdTypeUntilSet() {
        let interstitial = AdConfiguration()
        interstitial.isInterstitialAd = true
        XCTAssertFalse(interstitial.isVideoProgressIndicatorVisible)
        interstitial.videoControlsConfig.isVideoProgressIndicatorVisibleOverride = true
        XCTAssertTrue(interstitial.isVideoProgressIndicatorVisible)

        let rewarded = AdConfiguration()
        rewarded.isInterstitialAd = true
        rewarded.isRewarded = true
        XCTAssertTrue(rewarded.isVideoProgressIndicatorVisible)
        rewarded.videoControlsConfig.isVideoProgressIndicatorVisibleOverride = false
        XCTAssertFalse(rewarded.isVideoProgressIndicatorVisible)
    }

    func testCloseButtonArea() {
        let adConfiguration = VideoControlsConfiguration()
        XCTAssertEqual(adConfiguration.closeButtonArea, PrebidConstants.BUTTON_AREA_DEFAULT.doubleValue)
    }
    
    func testDefaultCloseButtonPosition() {
        let adConfiguration = VideoControlsConfiguration()
        XCTAssertTrue(adConfiguration.closeButtonPosition == .topRight)
    }
    
    func testDefaultSkipButtonArea() {
        let adConfiguration = VideoControlsConfiguration()
        XCTAssertEqual(adConfiguration.skipButtonArea, PrebidConstants.BUTTON_AREA_DEFAULT.doubleValue)
    }
    
    func testDefaultSkipButtonPosition() {
        let adConfiguration = VideoControlsConfiguration()
        XCTAssertEqual(adConfiguration.skipButtonPosition, .topLeft)
    }
    
    func testDefaultSkipButtonDelay() {
        let adConfiguration = VideoControlsConfiguration()
        XCTAssertEqual(adConfiguration.skipDelay, PrebidConstants.SKIP_DELAY_DEFAULT.doubleValue)
    }
    
    func testInitWithORTBAdConfiguration() {
        let adConfiguration = VideoControlsConfiguration()
        
        let ortbAdConfig = ORTBAdConfiguration()
        ortbAdConfig.isMuted = false
        ortbAdConfig.maxVideoDuration = 40
        ortbAdConfig.skipButtonArea = 0.3
        ortbAdConfig.skipButtonPosition = "topleft"
        ortbAdConfig.closeButtonArea = 0.3
        ortbAdConfig.closeButtonPosition = "topleft"
        ortbAdConfig.isAutoCloseOnCompletionEnabled = false
        ortbAdConfig.isVideoProgressIndicatorVisible = true

        adConfiguration.initialize(with: ortbAdConfig)

        XCTAssertEqual(adConfiguration.isMuted, false)
        XCTAssertEqual(adConfiguration.maxVideoDuration?.doubleValue, 40)
        XCTAssertEqual(adConfiguration.skipButtonArea, 0.3)
        XCTAssertEqual(adConfiguration.skipButtonPosition, .topLeft)
        XCTAssertEqual(adConfiguration.closeButtonArea, 0.3)
        XCTAssertEqual(adConfiguration.closeButtonPosition, .topLeft)
        XCTAssertFalse(adConfiguration.isAutoCloseOnCompletionEnabled)
        XCTAssertEqual(adConfiguration.isVideoProgressIndicatorVisibleOverride, true)

    }
}
