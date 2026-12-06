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

@_spi(PBMInternal) @testable import PrebidMobile

class UIViewExtensionsTest: XCTestCase {
    
    func testisVisible() {
        
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 560, height: 420))
        let root = UIView(frame: CGRect(x: 10, y: 10, width: 240, height: 400))
        
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 80))
        
        XCTAssertFalse(view.isVisible())
        
        window.addSubview(root)
        root.addSubview(view)
        
        XCTAssertTrue(view.isVisible())
        
        view.isHidden = true
        XCTAssertFalse(view.isVisible())
        
        view.isHidden = false
        view.alpha = 0
        XCTAssertFalse(view.isVisible())
        
        view.alpha = 0.5
        view.frame = CGRect(origin: CGPoint(x: view.frame.origin.x - view.frame.size.width, y: view.frame.origin.y), size: view.frame.size);
        XCTAssertFalse(view.isVisible())
        
        view.frame = CGRect(origin: CGPoint(x: 0, y: 0), size: view.frame.size);
        XCTAssertTrue(view.isVisible())
    }
    
    func testIsVisibleInView() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 560, height: 420))
        
        //a view below the tested one - should not impact
        let root0 = UIView(frame: CGRect(x: 10, y: 10, width: 240, height: 400))
        window.addSubview(root0)
        
        //the tested view
        let root = UIView(frame: CGRect(x: 10, y: 10, width: 240, height: 400))
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 80))
        root.addSubview(view)
        window.addSubview(root)
        XCTAssertTrue(view.isVisible(inViewLegacy: view.superview))
        
        //a visible view above the tested one
        let root2 = UIView(frame: CGRect(x: 10, y: 10, width: 240, height: 400))
        window.addSubview(root2)
        XCTAssertFalse(view.isVisible(inViewLegacy: view.superview))
        
        //the invisble above view
        root2.isHidden = true
        XCTAssertTrue(view.isVisible(inViewLegacy: view.superview))
        
        //a subview of the invisible above view is not drawn either
        root2.addSubview(UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200)))
        XCTAssertTrue(view.isVisible(inViewLegacy: view.superview))
    }

    // MARK: - Views in front of the ad at window level

    private func makeAdInWindow() -> (window: UIWindow, ad: UIView) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let root = UIView(frame: window.bounds)
        let adView = UIView(frame: CGRect(x: 50, y: 100, width: 300, height: 250))
        root.addSubview(adView)
        window.addSubview(root)
        return (window, adView)
    }

    func testViewInFrontOutsideTheAdDoesNotHideIt() {
        let (window, adView) = makeAdInWindow()
        window.addSubview(UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1)))
        window.addSubview(UIView(frame: CGRect(x: 320, y: 720, width: 60, height: 60)))
        XCTAssertTrue(adView.isVisible())
    }

    func testViewInFrontCoveringPartOfTheAdDoesNotHideIt() {
        let (window, adView) = makeAdInWindow()
        window.addSubview(UIView(frame: CGRect(x: 0, y: 100, width: 400, height: 125)))
        XCTAssertTrue(adView.isVisible())
    }

    func testViewInFrontCoveringTheAdHidesIt() {
        let (window, adView) = makeAdInWindow()
        window.addSubview(UIView(frame: window.bounds))
        XCTAssertFalse(adView.isVisible())
    }

    func testTransparentViewInFrontCoveringTheAdStillHidesIt() {
        let (window, adView) = makeAdInWindow()
        let overlay = UIView(frame: window.bounds)
        overlay.backgroundColor = .clear
        window.addSubview(overlay)
        XCTAssertFalse(adView.isVisible())
    }

    func testViewsInFrontCoveringTheAdTogetherHideIt() {
        let (window, adView) = makeAdInWindow()
        window.addSubview(UIView(frame: CGRect(x: 0, y: 0, width: 400, height: 225)))
        window.addSubview(UIView(frame: CGRect(x: 0, y: 225, width: 400, height: 575)))
        XCTAssertFalse(adView.isVisible())
    }

    func testSubviewOfZeroSizeViewInFrontCoveringTheAdHidesIt() {
        let (window, adView) = makeAdInWindow()
        let container = UIView(frame: .zero)
        container.addSubview(UIView(frame: window.bounds))
        window.addSubview(container)
        XCTAssertFalse(adView.isVisible())
    }

    func testViewInFrontCoveringTheUnclippedPartOfTheAdHidesIt() {
        let (window, adView) = makeAdInWindow()
        // Only the top 50 points of the ad are inside the clipping container.
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 400, height: 150))
        container.clipsToBounds = true
        adView.superview?.addSubview(container)
        container.addSubview(adView)
        XCTAssertTrue(adView.isVisible())

        window.addSubview(UIView(frame: CGRect(x: 0, y: 0, width: 400, height: 150)))
        XCTAssertFalse(adView.isVisible())
    }

    func testHiddenViewInFrontWithSubviewsDoesNotHideTheAd() {
        let (window, adView) = makeAdInWindow()
        let overlay = UIView(frame: window.bounds)
        overlay.addSubview(UIView(frame: window.bounds))
        window.addSubview(overlay)

        overlay.isHidden = true
        XCTAssertTrue(adView.isVisible())

        overlay.isHidden = false
        overlay.alpha = 0
        XCTAssertTrue(adView.isVisible())
    }
}
