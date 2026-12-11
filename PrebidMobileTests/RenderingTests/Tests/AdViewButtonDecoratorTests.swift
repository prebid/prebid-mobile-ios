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

class AdViewButtonDecoratorTests: XCTestCase {
    
    var buttonDecorator: AdViewButtonDecorator!
    
    override func setUp() {
        super.setUp()
        buttonDecorator = AdViewButtonDecorator()
    }
    
    override func tearDown() {
        buttonDecorator = nil
        super.tearDown()
    }
    
    func testButtonTappedAction() {
        XCTAssertNotNil(buttonDecorator)
        let expectation = self.expectation(description: "buttonTappedAction")
        buttonDecorator.buttonTouchUpInsideBlock = {
            expectation.fulfill()
        }
        
        buttonDecorator.buttonTappedAction()
        waitForExpectations(timeout: 1, handler: nil)
    }
    
    func testGetButtonSize() {
        //There is no image by default
        XCTAssertNil(buttonDecorator.button.currentImage)
        buttonDecorator.buttonArea = 0.25

        // In a window the button is sized from the window's shorter side, whichever way round it is.
        let window = addButtonToWindow(size: CGSize(width: 300, height: 600))
        XCTAssertEqual(buttonDecorator.getButtonSize(), CGSize(width: 75, height: 75))

        window.frame = CGRect(x: 0, y: 0, width: 600, height: 300)
        XCTAssertEqual(buttonDecorator.getButtonSize(), CGSize(width: 75, height: 75))

        let image = PrebidImagesRepository.closeButton.base64DecodedImage
        buttonDecorator.setImage(image!)
        XCTAssertEqual(buttonDecorator.button.currentImage?.pngData(), image?.pngData())
    }

    // Before the button is in a window there is nothing but the screen to size it from.
    func testGetButtonSizeWithoutWindow() {
        buttonDecorator.buttonArea = 0.25

        let sizeValue = Functions.shortestScreenSide * 0.25
        XCTAssertEqual(buttonDecorator.getButtonSize(), CGSize(width: sizeValue, height: sizeValue))
    }

    // A small area or a narrow window does not shrink the button below 25pt.
    func testGetButtonSizeMinimum() {
        let window = addButtonToWindow(size: CGSize(width: 320, height: 600))
        let minimum = CGSize(width: 25, height: 25)

        // 10% of a 320pt Slide Over window is 32pt, above the minimum.
        buttonDecorator.buttonArea = 0.1
        XCTAssertEqual(buttonDecorator.getButtonSize(), CGSize(width: 32, height: 32))

        buttonDecorator.buttonArea = 0.05
        XCTAssertEqual(buttonDecorator.getButtonSize(), minimum)

        buttonDecorator.buttonArea = 0
        XCTAssertEqual(buttonDecorator.getButtonSize(), minimum)

        buttonDecorator.buttonArea = 0.1
        window.frame = CGRect(x: 0, y: 0, width: 200, height: 600)
        XCTAssertEqual(buttonDecorator.getButtonSize(), minimum)

        buttonDecorator.updateButtonConstraintsIfNeeded()
        XCTAssertEqual(buttonWidthConstraint()?.constant, 25)
    }

    func testGetButtonConstraintConstant() {
        XCTAssertNil(buttonDecorator.button.currentImage)
        buttonDecorator.buttonArea = 0.1
        addButtonToWindow(size: CGSize(width: 300, height: 600))

        // Half of the 30pt button.
        XCTAssertEqual(buttonDecorator.getButtonConstraintConstant(), 15)

        // Outside 5...30 the default margin applies.
        buttonDecorator.buttonArea = 0.25
        XCTAssertEqual(buttonDecorator.getButtonConstraintConstant(), CGFloat(PrebidConstants.BUTTON_CONSTRAINT.doubleValue))

        buttonDecorator.buttonArea = 0.02
        XCTAssertEqual(buttonDecorator.getButtonConstraintConstant(), CGFloat(PrebidConstants.BUTTON_CONSTRAINT.doubleValue))

        // MRAID creatives draw their own margin.
        buttonDecorator.buttonArea = 0.1
        buttonDecorator.isMRAID = true
        XCTAssertEqual(buttonDecorator.getButtonConstraintConstant(), 0)
    }

    // A window resized under Split View, Slide Over or Stage Manager resizes the button on the
    // next layout pass; a pass with nothing changed keeps the constraints it has.
    func testUpdateButtonConstraintsIfNeeded() {
        buttonDecorator.buttonArea = 0.1
        let window = addButtonToWindow(size: CGSize(width: 300, height: 600))
        XCTAssertEqual(buttonWidthConstraint()?.constant, 30)

        let constraint = buttonWidthConstraint()
        buttonDecorator.updateButtonConstraintsIfNeeded()
        XCTAssertTrue(buttonWidthConstraint() === constraint)

        // Rotating swaps the sides without changing the shorter one.
        window.frame = CGRect(x: 0, y: 0, width: 600, height: 300)
        buttonDecorator.updateButtonConstraintsIfNeeded()
        XCTAssertTrue(buttonWidthConstraint() === constraint)

        window.frame = CGRect(x: 0, y: 0, width: 280, height: 600)
        buttonDecorator.updateButtonConstraintsIfNeeded()
        XCTAssertEqual(buttonWidthConstraint()?.constant, 28)
    }

    // A button added before its view is in a window is sized from the screen, then from the
    // window once a layout pass runs there.
    func testUpdateButtonConstraintsIfNeededAfterMovingIntoWindow() {
        buttonDecorator.buttonArea = 0.1
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 280, height: 560))
        buttonDecorator.addButton(to: view, displayView: view)
        XCTAssertEqual(buttonWidthConstraint()?.constant, Functions.shortestScreenSide * 0.1)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 280, height: 560))
        window.addSubview(view)
        buttonDecorator.updateButtonConstraintsIfNeeded()
        XCTAssertEqual(buttonWidthConstraint()?.constant, 28)
    }

    // The 32pt close button in a 320pt window takes taps 6pt around it, 44pt across in all.
    func testButtonTakesTapsAroundIt() {
        buttonDecorator.buttonArea = 0.1
        let window = addButtonToWindow(size: CGSize(width: 320, height: 600))
        window.layoutIfNeeded()

        // Top right, 16pt in from the edges.
        let button = buttonDecorator.button
        XCTAssertEqual(button.frame, CGRect(x: 272, y: 16, width: 32, height: 32))

        guard let view = button.superview else {
            XCTFail("The button is in no view")
            return
        }
        XCTAssertTrue(view.hitTest(CGPoint(x: 267, y: 32), with: nil) === button)
        XCTAssertTrue(view.hitTest(CGPoint(x: 288, y: 11), with: nil) === button)
        XCTAssertTrue(view.hitTest(CGPoint(x: 265, y: 32), with: nil) === view)
        XCTAssertTrue(view.hitTest(CGPoint(x: 288, y: 9), with: nil) === view)
    }

    @discardableResult
    private func addButtonToWindow(size: CGSize) -> UIWindow {
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        let view = UIView(frame: window.bounds)
        window.addSubview(view)
        buttonDecorator.addButton(to: view, displayView: view)
        return window
    }

    private func buttonWidthConstraint() -> NSLayoutConstraint? {
        buttonDecorator.button.superview?.constraints.first {
            $0.firstItem === buttonDecorator.button && $0.firstAttribute == .width
        }
    }
    
    func testAddButtonToView() {
        
        XCTAssertEqual(buttonDecorator.button.allTargets.count, 0)
        
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        
        buttonDecorator.addButton(to: view, displayView: view)
        XCTAssertEqual(buttonDecorator.button.allTargets.count, 1)
        
        let subView = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
        view.addSubview(subView)
        buttonDecorator.bringButtonToFront()
        XCTAssertEqual(view.subviews.count, 2)
        XCTAssertEqual(buttonDecorator.button, view.subviews.last)
        
        buttonDecorator.sendSubviewToBack()
        XCTAssertEqual(buttonDecorator.button, view.subviews.first)
        
        buttonDecorator.removeButtonFromSuperview()
        XCTAssertEqual(view.subviews.count, 1)
    }
    
    func testDefaultButtonPosition() {
        XCTAssertTrue(buttonDecorator.buttonPosition == .topRight)
    }
}
