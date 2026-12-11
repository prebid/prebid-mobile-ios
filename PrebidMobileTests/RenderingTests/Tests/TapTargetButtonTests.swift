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
@testable import PrebidMobile

class TapTargetButtonTests: XCTestCase {

    // A 25pt button takes taps up to 9.5pt outside its frame on each side, 44pt across in all.
    func testSmallButtonTakesTapsAroundIt() {
        let button = TapTargetButton(frame: CGRect(x: 0, y: 0, width: 25, height: 25))

        XCTAssertEqual(button.tapTargetBounds, CGRect(x: -9.5, y: -9.5, width: 44, height: 44))
        XCTAssertTrue(button.point(inside: CGPoint(x: -9, y: 12), with: nil))
        XCTAssertTrue(button.point(inside: CGPoint(x: 34, y: 34), with: nil))
        XCTAssertFalse(button.point(inside: CGPoint(x: -10, y: 12), with: nil))
        XCTAssertFalse(button.point(inside: CGPoint(x: 12, y: 35), with: nil))
    }

    // A button of 44pt or more takes taps in its own bounds only.
    func testLargeButtonKeepsItsBounds() {
        let button = TapTargetButton(frame: CGRect(x: 0, y: 0, width: 60, height: 60))

        XCTAssertEqual(button.tapTargetBounds, CGRect(x: 0, y: 0, width: 60, height: 60))
        XCTAssertTrue(button.point(inside: CGPoint(x: 59, y: 30), with: nil))
        XCTAssertFalse(button.point(inside: CGPoint(x: -1, y: 30), with: nil))
    }

    // A text button such as Learn More is wide enough but 39pt tall, so it grows 2.5pt up and down.
    func testWideButtonGrowsOnlyWhereItIsShort() {
        let button = TapTargetButton(frame: CGRect(x: 0, y: 0, width: 120, height: 39))

        XCTAssertEqual(button.tapTargetBounds, CGRect(x: 0, y: -2.5, width: 120, height: 44))
        XCTAssertTrue(button.point(inside: CGPoint(x: 60, y: -2), with: nil))
        XCTAssertFalse(button.point(inside: CGPoint(x: 60, y: -3), with: nil))
        XCTAssertFalse(button.point(inside: CGPoint(x: -1, y: 20), with: nil))
    }

    // Hit testing finds the button for a tap just outside its frame, and the view behind it beyond that.
    func testHitTestFindsTheButtonOutsideItsFrame() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let button = TapTargetButton(frame: CGRect(x: 100, y: 100, width: 25, height: 25))
        view.addSubview(button)

        XCTAssertTrue(view.hitTest(CGPoint(x: 91, y: 112), with: nil) === button)
        XCTAssertTrue(view.hitTest(CGPoint(x: 112, y: 134), with: nil) === button)
        XCTAssertTrue(view.hitTest(CGPoint(x: 90, y: 112), with: nil) === view)
        XCTAssertTrue(view.hitTest(CGPoint(x: 112, y: 135), with: nil) === view)
    }

    func testHiddenButtonTakesNoTaps() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let button = TapTargetButton(frame: CGRect(x: 100, y: 100, width: 25, height: 25))
        view.addSubview(button)
        button.isHidden = true

        XCTAssertTrue(view.hitTest(CGPoint(x: 91, y: 112), with: nil) === view)
        XCTAssertTrue(view.hitTest(CGPoint(x: 112, y: 112), with: nil) === view)
    }

    // The 24pt mute controls: the container passes a tap around it on to whichever button is shown.
    func testContainerPassesTapsAroundItToTheVisibleButton() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let container = TapTargetContainerView(frame: CGRect(x: 50, y: 50, width: 24, height: 24))
        let muteButton = TapTargetButton(frame: CGRect(x: 0, y: 0, width: 24, height: 24))
        let unmuteButton = TapTargetButton(frame: CGRect(x: 0, y: 0, width: 24, height: 24))
        container.addSubview(muteButton)
        container.addSubview(unmuteButton)
        view.addSubview(container)

        muteButton.isHidden = true
        XCTAssertTrue(view.hitTest(CGPoint(x: 41, y: 62), with: nil) === unmuteButton)
        XCTAssertTrue(view.hitTest(CGPoint(x: 62, y: 83), with: nil) === unmuteButton)
        XCTAssertTrue(view.hitTest(CGPoint(x: 62, y: 62), with: nil) === unmuteButton)
        XCTAssertTrue(view.hitTest(CGPoint(x: 39, y: 62), with: nil) === view)

        muteButton.isHidden = false
        unmuteButton.isHidden = true
        XCTAssertTrue(view.hitTest(CGPoint(x: 41, y: 62), with: nil) === muteButton)

        // With neither shown, nothing outside the container's own bounds is taken.
        muteButton.isHidden = true
        XCTAssertTrue(view.hitTest(CGPoint(x: 41, y: 62), with: nil) === view)
    }
}
