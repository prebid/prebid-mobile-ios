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

import Foundation
import XCTest

import UIKit
import AdSupport
@_spi(PBMInternal) @testable import PrebidMobile

// MARK: - Mocks

class MockWKNavigationAction : WKNavigationAction {
    override var request: URLRequest {
        return mockedRequest ?? URLRequest(url: URL(string: "openx.com")!)
    }
    
    var mockedRequest: URLRequest?
    
    init(mockedRequest: URLRequest? = nil) {
        self.mockedRequest = mockedRequest
    }
}

// MARK: - TestCase

class PBMWebViewTest : XCTestCase, WebViewDelegate {
    
    // MARK: - Test Properties
    
    let openxURL = URL(string: "openx.com")!
    
    let testEmptyString = ""
    let testHTML = "<HTML><body style='margin: 0; padding: 0;'><div id=\"ad\">\n<a href=\"http://openx.com/product/ad-server/\">\n<img src=\"data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==\" alt=\"Banner Advertisement\" height=\"50\" width=\"320\"></a>\n</div></body></HTML>"
    let testHTMLMissingOpeningTag = "<body style='margin: 0; padding: 0;'><div id=\"ad\">\n<a href=\"http://openx.com/product/ad-server/\">\n<img src=\"data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==\" alt=\"Banner Advertisement\" height=\"50\" width=\"320\"></a>\n</div></body></HTML>"
    let testHTMLMissingClosingTag = "<HTML><body style='margin: 0; padding: 0;'><div id=\"ad\">\n<a href=\"http://openx.com/product/ad-server/\">\n<img src=\"data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==\" alt=\"Banner Advertisement\" height=\"50\" width=\"320\"></a>\n</div></body>"
    
    var expectationWebViewFailed: XCTestExpectation?
    var expectationWebViewReadyToDisplay: XCTestExpectation?
    var expectationWebViewReceivedMRAIDLink: XCTestExpectation?
    var expectationWebViewShouldOpenExternalLink: XCTestExpectation?
    
    var expectationCommandExecuted: XCTestExpectation?
    
    var readyToDisplayBlock: (() -> Void)?
    
    private var logToFile: LogToFileLock?
    
    override func tearDown() {
        expectationCommandExecuted = nil
        logToFile = nil
        
        super.tearDown()
    }
    
    private func makeWebView(frame: CGRect = .zero, creativeModel: CreativeModel? = nil,
                             targeting: Targeting = .shared) -> WebView {
        let webView = WebView(frame: frame, creativeModel: creativeModel, targeting: targeting)
        webView.libraryManager = MockPrebidJSLibraryManager.bundledMRAID()
        return webView
    }

    private func waitForMRAID(_ webView: WebView) {
        let ready = expectation(for: NSPredicate { _, _ in
            webView.mraidState == .defaultState
        }, evaluatedWith: webView)
        wait(for: [ready], timeout: 30)
    }

    // MARK: - Test Initial Settings
    
    func testRequiredProperties() {
        let webView = makeWebView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let webViewConfig = webView.internalWebView.configuration
        
        //MRAID-required properties
        //see section '8.4 Video' (page 68) of MRAID 3.0 specification
        XCTAssertTrue(webViewConfig.allowsInlineMediaPlayback)
        if #available(iOS 10.0, *) {
            XCTAssertEqual(webViewConfig.mediaTypesRequiringUserActionForPlayback, [])
        } else {
            XCTAssertFalse(webViewConfig.mediaPlaybackRequiresUserAction)
        }
    }
    
    // MARK: - Test Utilites
    
    func testIsVisible() {
        
        // Test objects
        
        let parentView = UIView()
        let parentWindow = UIWindow()
        let testView = UIView()
        
        parentWindow.isHidden = false
        
        // TEST: invalid param
        
        XCTAssertFalse(WebView.isVisibleView(nil))
        XCTAssertFalse(WebView.isVisibleView(testView))
        XCTAssertFalse(WebView.isVisibleView(parentWindow))
        
        // TEST: with parent UIView
        
        parentView.addSubview(testView)
        XCTAssertFalse(WebView.isVisibleView(testView))
        
        testView.removeFromSuperview()
        
        // Tests: with parent UIWindow
        
        parentWindow.addSubview(testView)
        XCTAssertFalse(WebView.isVisibleView(testView))
        
        let unitFrame = CGRect(x: 0, y: 0, width: 1, height: 1)
        parentWindow.frame = unitFrame
        parentView.frame = unitFrame
        testView.frame = unitFrame
        XCTAssertTrue(WebView.isVisibleView(testView))
        
        // TEST: move out of range
        
        parentWindow.frame  = CGRect(x: 0.0, y: 0.0, width: 100, height: 100)
        testView.frame      = CGRect(x: 101.0, y: 101.0, width: 100, height: 100)
        XCTAssertFalse(WebView.isVisibleView(testView))
        
        testView.removeFromSuperview()
        testView.frame = CGRect(x: 0.0, y: 0.0, width: 100, height: 100)
        
        // TEST: with parent complex hierarchy
        
        parentView.addSubview(testView)
        parentWindow.addSubview(parentView)
        
        XCTAssertTrue(WebView.isVisibleView(testView))
    }
    
    func testIsVisible2() {
        // +--------+
        // |root    |
        // |   +-------------------+
        // |   |grandparent        |
        // |   |        +------+   |
        // |   |        |parent|   |
        // |   +--------|      |---+
        // |        |   |      |
        // |        |   |      |
        // |      +--------+   |
        // |      |view    |   |
        // |      |        |   |
        // |      +--------+   |
        // |        |   |      |
        // |        |   +------+
        // |        |
        // +--------+
        //
        // +-------------+-------+-----+-------+
        // |    view     | p-glob|p-loc|  size |
        // +-------------+-------+-----+-------+
        // | root        |  0, 0 | 0, 0|  9x16 |
        // | grandparent |  4, 2 | 4, 2| 20x 4 |
        // | parent      | 12, 4 | 8, 2|  7x10 |
        // | view        |  6, 9 |-6, 5|  9x 3 |
        // +-------------+-------+-----+-------+
        
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let root = UIView(frame: CGRect(x: 0, y: 0, width: 90, height: 160))
        let grandparent = UIView(frame: CGRect(x: 40, y: 20, width: 200, height: 40))
        let parent = UIView(frame: CGRect(x: 80, y: 20, width: 70, height: 100))
        let view = UIView(frame: CGRect(x: -60, y: 50, width: 90, height: 30))
        
        window.addSubview(root)
        root.addSubview(grandparent)
        grandparent.addSubview(parent)
        parent.addSubview(view)
        
        window.isHidden = false
        
        XCTAssertTrue(WebView.isVisibleView(root))
        XCTAssertTrue(WebView.isVisibleView(grandparent))
        XCTAssertTrue(WebView.isVisibleView(parent))
        XCTAssertTrue(WebView.isVisibleView(view))
        
        grandparent.clipsToBounds = true
        
        XCTAssertTrue(WebView.isVisibleView(root))
        XCTAssertTrue(WebView.isVisibleView(grandparent))
        XCTAssertTrue(WebView.isVisibleView(parent))
        XCTAssertFalse(WebView.isVisibleView(view))
        
        XCTAssertEqual(parent.viewExposure, Factory.createViewExposure(exposureFactor: 0.2, visibleRectangle: CGRect(x: 0, y: 0, width: 70, height: 20)));
        XCTAssertEqual(view.viewExposure, Factory.ViewExposureType.zero);
        
        grandparent.clipsToBounds = false
        root.clipsToBounds = true
        
        XCTAssertTrue(WebView.isVisibleView(root))
        XCTAssertTrue(WebView.isVisibleView(grandparent))
        XCTAssertFalse(WebView.isVisibleView(parent))
        XCTAssertTrue(WebView.isVisibleView(view))
        
        XCTAssertEqual(grandparent.viewExposure, Factory.createViewExposure(exposureFactor: 0.25, visibleRectangle: CGRect(x: 0, y: 0, width: 50, height: 40)));
        XCTAssertEqual(parent.viewExposure, Factory.ViewExposureType.zero);
        XCTAssertEqual(view.viewExposure, Factory.createViewExposure(exposureFactor: 1.0/3, visibleRectangle: CGRect(x: 0, y: 0, width: 30, height: 30)));
        
        parent.clipsToBounds = true
        
        XCTAssertTrue(WebView.isVisibleView(root))
        XCTAssertTrue(WebView.isVisibleView(grandparent))
        XCTAssertFalse(WebView.isVisibleView(parent))
        XCTAssertFalse(WebView.isVisibleView(view))
        
        XCTAssertEqual(view.viewExposure, Factory.ViewExposureType.zero);
    }
    
    func testIsVisible3() {
        // +------+
        // |root  |
        // |      |   +------+
        // |      |   |parent|
        // |      |   |      |
        // |   +---------+   |
        // |   |view     |   |
        // |   |         |   |
        // |   +---------+   |
        // |      |   |      |
        // |      |   +------+
        // |      |
        // +------+
        //
        // +-------------+-------+-----+-------+
        // |    view     | p-glob|p-loc|  size |
        // +-------------+-------+-----+-------+
        // | root        |  0, 0 | 0, 0|  9x12 |
        // | parent      | 10, 2 |10, 2|  7x 8 |
        // | view        |  3, 5 |-7, 3| 10x 3 |
        // +-------------+-------+-----+-------+
        
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let root = UIView(frame: CGRect(x: 0, y: 0, width: 90, height: 120))
        let parent = UIView(frame: CGRect(x: 100, y: 20, width: 70, height: 80))
        let view = UIView(frame: CGRect(x: -70, y: 30, width: 100, height: 30))
        
        window.addSubview(root)
        root.addSubview(parent)
        parent.addSubview(view)
        
        window.isHidden = false
        
        XCTAssertTrue(WebView.isVisibleView(root))
        XCTAssertTrue(WebView.isVisibleView(parent))
        XCTAssertTrue(WebView.isVisibleView(view))
        
        root.clipsToBounds = true
        
        XCTAssertTrue(WebView.isVisibleView(root))
        XCTAssertFalse(WebView.isVisibleView(parent))
        XCTAssertTrue(WebView.isVisibleView(view))
        
        parent.clipsToBounds = true
        
        XCTAssertTrue(WebView.isVisibleView(root))
        XCTAssertFalse(WebView.isVisibleView(parent))
        XCTAssertFalse(WebView.isVisibleView(view))
        
        root.clipsToBounds = false
        
        XCTAssertTrue(WebView.isVisibleView(root))
        XCTAssertTrue(WebView.isVisibleView(parent))
        XCTAssertTrue(WebView.isVisibleView(view))
        
        parent.clipsToBounds = false
        
        parent.isHidden = true;
        
        XCTAssertTrue(WebView.isVisibleView(root))
        XCTAssertFalse(WebView.isVisibleView(parent))
        XCTAssertFalse(WebView.isVisibleView(view))
    }
    
    func testAnyToJSONDict() {
        
        //Test valid input
        XCTAssertNotNil(WebView.anyToJSONDict( "{}"))
        XCTAssertNotNil(WebView.anyToJSONDict( "{\"test\" : {\"key\" : \"value\", \"vlue\" : \"key\"}}"))
        
        //Confirm that invalid input will result in a nil
        XCTAssertNil(WebView.anyToJSONDict( nil))
        XCTAssertNil(WebView.anyToJSONDict( UIView()))
        XCTAssertNil(WebView.anyToJSONDict( [""]))
        XCTAssertNil(WebView.anyToJSONDict( ["":""]))
        XCTAssertNil(WebView.anyToJSONDict( ""))
        XCTAssertNil(WebView.anyToJSONDict( "test"))
        XCTAssertNil(WebView.anyToJSONDict( "test{}"))
        XCTAssertNil(WebView.anyToJSONDict( "⛵"))
        XCTAssertNil(WebView.anyToJSONDict( "Ũ"))
        XCTAssertNil(WebView.anyToJSONDict( "[]"))
    }
    
    func testWebViewStateDescription() {
        let cases: [WebViewState] = [.unloaded, .loading,  .loaded]
        
        cases.forEach {
            let description = WebView.webViewStateDescription($0)
            
            // use switch to be sure that all cases are listed
            switch $0 {
            case .unloaded      : XCTAssertEqual(description, "unloaded")
            case .loading       : XCTAssertEqual(description, "loading")
            case .loaded        : XCTAssertEqual(description, "loaded")
            @unknown default:
                return
            }
        }
    }
    
    func testChangeToMRAIDState() {
        let webView = makeWebView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
        
        XCTAssertEqual(webView.mraidState, .notEnabled)
        webView.changeToMRAIDState(.defaultState)
        XCTAssertEqual(webView.mraidState, .defaultState)
    }
    
    // MARK: - Test UIGestureRecognizerDelegate
    func testsGestureRecognizerDelegate() {
        let webView = makeWebView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
        
        XCTAssertTrue(webView.gestureRecognizer(UIGestureRecognizer(), shouldRecognizeSimultaneouslyWith:UIGestureRecognizer()))
    }
    
    // MARK: - Test WKUIDelegate
    func testWindowOpenTargets() {
        Log.logToFile = true
        for sendTap in [true, false] {
            
            //This is the "target" field for window.open(url, target)
            for target in ["_self", "_blank", "_top"] {
                
                //WKWebView suppresses window.open when the target is _blank
                let webViewWillSuppressWindowOpen = ["_blank", ""].contains(target)
                
                //When window.open is not suppressed and we send a tap, we expect a clickthrough
                let expectClickThrough = !webViewWillSuppressWindowOpen && sendTap
                
                //When window.open is not suppressed and we do NOT send a tap, we expect a message saying that an autoclick was suppressed.
                let expectAutoClickSuppressionMessage = !webViewWillSuppressWindowOpen && !sendTap
                
                windowOpen(sendTap:sendTap, target:target, expectClickThrough:expectClickThrough, expectAutoClickSuppressionMessage: expectAutoClickSuppressionMessage)
            }
        }
    }
    
    func windowOpen(sendTap:Bool, target:String, expectClickThrough:Bool, expectAutoClickSuppressionMessage:Bool) {
        logToFile = nil
        logToFile = .init()
        
        let webView = makeWebView()
        webView.delegate = self
        
        //Fake a tap on the webview
        if (sendTap) {
            webView.recordTapEvent(webView.tapGestureRecognizer)
        }
        
        self.expectationWebViewShouldOpenExternalLink = expectation(description: "expectationWebViewShouldOpenExternalLink")
        if (!expectClickThrough) {
            self.expectationWebViewShouldOpenExternalLink?.isInverted = true
        }
        
        let html =
        """
        <html><body><script>
        console.log('Before window.open');
        window.open('http://foo.com', '\(target)');
        console.log('After window.open');
        </script></body></html>
        """
        
        webView.loadHTML(html, baseURL:nil, injectMraidJs:true)
        
        XCTAssertEqual(webView.mraidState, .notEnabled)
        XCTAssertEqual(webView.state, .loading)
        
        self.waitForExpectations(timeout: 5) { (error) in
            if error != nil {
                Log.info("sendTap:\(sendTap), target:\"\(target)\", expectClickThrough: \(expectClickThrough), expectAutoClickSuppressionMessage:\(expectAutoClickSuppressionMessage)")
            }
        }
        
        //Make sure the log contains a "before" and "after" message to verify that the window.open command ran without error.
        let log = Log.getLogFileAsString() ?? ""
        print("Log: \(log)")
        XCTAssertTrue(log.contains("Before window.open"))
        XCTAssertTrue(log.contains("After window.open"))
        
        let expected = expectAutoClickSuppressionMessage
        //Note: under iOS14 the opened URL maybe http://www.foo.com/ or http://foo.com/
        let actual = log.contains("Auto-click suppression is preventing navigation to: ")
        XCTAssert(expected == actual, "Auto-click suppression message: Expected \(expected), got \(actual) for sendTap:\(sendTap), target:[\(target)]")
    }
    
    
    // MARK: - Test WKNavigationDelegate
    
    func testDecidePolicyForNavigationActionUnprocessingCases(){
        let webView = makeWebView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
        logToFile = .init()
        
        // Test: no url
        webView.webView(webView.internalWebView, decidePolicyFor: WKNavigationAction(), decisionHandler: { policy in
            let log = Log.getLogFileAsString() ?? ""
            XCTAssertTrue(log.contains("No URL found on WKWebView navigation"))
            XCTAssertEqual(policy, .cancel)
        })
        
        // Test: first url
        XCTAssertEqual(webView.state, .loading)
        let navigationAction = MockWKNavigationAction()
        navigationAction.mockedRequest = URLRequest(url: openxURL)
        webView.webView(webView.internalWebView, decidePolicyFor: navigationAction, decisionHandler: { policy in
            XCTAssertEqual(policy, .allow)
        })
        
        // Test: view in some intermediate state
        webView.state = .unloaded
        webView.webView(webView.internalWebView, decidePolicyFor: navigationAction, decisionHandler: { policy in
            let log = Log.getLogFileAsString() ?? ""
            XCTAssertTrue(log.contains("Unexpected state "))
            XCTAssertEqual(policy, .cancel)
        })
        
        // Test: Prevent malicious auto-clicking
        webView.state = .loaded
        webView.webView(webView.internalWebView, decidePolicyFor: navigationAction, decisionHandler: { policy in
            let log = Log.getLogFileAsString() ?? ""
            XCTAssertTrue(log.contains("User has not recently tapped."))
            XCTAssertEqual(policy, .cancel)
        })
    }
    
    func testDecidePolicyForNavigationActionMRAIDLink(){
        let webView = makeWebView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
        webView.delegate = self
        
        expectationWebViewReceivedMRAIDLink = expectation(description: "expectationWebViewShouldOpenMRAID")
        expectationWebViewShouldOpenExternalLink = expectation(description: "expectationWebViewShouldOpenExternal")
        expectationWebViewShouldOpenExternalLink?.isInverted = true
        
        let navigationAction = MockWKNavigationAction()
        navigationAction.mockedRequest = URLRequest(url: URL(string: "mraid://test")!)
        
        webView.state = .loaded
        webView.recordTapEvent(webView.tapGestureRecognizer)
        
        webView.webView(webView.internalWebView, decidePolicyFor: navigationAction, decisionHandler: { policy in
            XCTAssertEqual(policy, .cancel)
        })
        
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testDecidePolicyForNavigationActionExternalLink(){
        let webView = makeWebView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
        webView.delegate = self
        
        expectationWebViewShouldOpenExternalLink = expectation(description: "expectationWebViewShouldOpenExternal")
        expectationWebViewReceivedMRAIDLink = expectation(description: "expectationWebViewShouldOpenMRAID")
        expectationWebViewReceivedMRAIDLink?.isInverted = true
        
        let navigationAction = MockWKNavigationAction()
        navigationAction.mockedRequest = URLRequest(url: openxURL)
        
        webView.state = .loaded
        webView.recordTapEvent(webView.tapGestureRecognizer)
        
        webView.webView(webView.internalWebView, decidePolicyFor: navigationAction, decisionHandler: { policy in
            XCTAssertEqual(policy, .cancel)
        })
        
        waitForExpectations(timeout: 3, handler: nil)
    }
    
    func testDidFinishNavigationReadyToDisplay() {
        let webView = makeWebView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
        webView.delegate = self
        XCTAssertNotEqual(webView.state, .loaded)
        
        expectationWebViewReadyToDisplay = expectation(description: "expectationWebViewReadyToDisplay")
        
        webView.webView(webView.internalWebView, didFinish:nil)
        
        waitForExpectations(timeout: 3, handler: { _ in
            webView.state = .loaded;
        })
    }
    
    func testDidFinishNavigation() {
        let webView = makeWebView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
        webView.delegate = self
        
        webView.state = .loaded;
        
        expectationWebViewReadyToDisplay = expectation(description: "expectationWebViewReadyToDisplay")
        expectationWebViewReadyToDisplay?.isInverted = true
        
        webView.webView(webView.internalWebView, didFinish:nil)
        
        waitForExpectations(timeout: 3, handler: { _ in
            webView.state = .loaded;
        })
    }
    
    func testDidFailNavigation() {
        let webView = makeWebView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
        webView.delegate = self
        
        expectationWebViewFailed = expectation(description: "expectationWebViewFailed")
        
        let error = NSError(domain:"Test", code: 0) as Error
        webView.webView(webView.internalWebView, didFail:nil, withError: error)
        
        waitForExpectations(timeout: 3, handler: { _ in
            webView.state = .loaded;
        })
    }
    
    // MARK: - GestureRecognizer
    
    func testInvokeRecordTapEvent() {
        let webView = makeWebView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
        
        // Test: should react only on internal tap recognizer
        XCTAssertFalse(webView.wasRecentlyTapped())
        webView.recordTapEvent(nil)
        webView.recordTapEvent(UITapGestureRecognizer())
        XCTAssertFalse(webView.wasRecentlyTapped())
        
        // Test: change internal state
        webView.recordTapEvent(webView.tapGestureRecognizer)
        XCTAssertTrue(webView.wasRecentlyTapped())
    }
    
    // MARK: - Test methods
    
    func testExpand() {
        let webView = makeWebView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
        XCTAssertEqual(webView.mraidState, .notEnabled)
        
        // TESTS: state must change
        // Block predicates read the Swift properties directly: no KVC, so the properties need no `@objc`.
        let expandedPredicate = NSPredicate { object, _ in (object as? WebView)?.mraidState == .expanded }
        expectation(for: expandedPredicate, evaluatedWith: webView, handler: nil)
        
        // A local document avoids external navigation and makes completion observable.
        let loadedPredicate = NSPredicate { object, _ in (object as? WebView)?.state == .loaded }
        expectation(for: loadedPredicate, evaluatedWith: webView, handler: nil)
        webView.expand(URL(string: "data:text/html,<html><body>expanded</body></html>")!)
        XCTAssertEqual(webView.state, .loading)
        waitForExpectations(timeout: 30)
    }

    func testExpandGlobalQueue() {
        
        class MockWebView: WebView {
            
            var thread: PBMThread?
            
            override func expand(_ url: URL) {
                expand(url, currentThread: thread ?? Thread.current)
            }
        }
        
        let webView = MockWebView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
        XCTAssertEqual(webView.mraidState, .notEnabled)
        
        let expectationCheckThread = self.expectation(description: "Check thread expectation")
        expectationCheckThread.expectedFulfillmentCount = 2
        
        let mockedThread = PBMThread { isCalledFromMainThread in
            expectationCheckThread.fulfill()
        }
        
        webView.thread = mockedThread
         
        DispatchQueue.global().async {
            webView.expand(self.openxURL, currentThread: mockedThread)
        }
        
        waitForExpectations(timeout: 3)
    }
    
    func testExpandInvalidMRAID() {
        let webView = makeWebView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
        webView.delegate = self
        
        XCTAssertEqual(webView.mraidState, .notEnabled)
        
        webView.libraryManager = nil
        
        expectationWebViewFailed = expectation(description: "expectationWebViewFailed")
        
        webView.expand(URL(string: "openx.com")!)
        
        waitForExpectations(timeout: 3)
    }
    
    // MARK: -  Methods
    
    func testInjectMRAIDForExpandContentEmptyFile() {
        let webView = makeWebView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
        
        webView.libraryManager = nil
        
        var testError: Error? = nil
        do {
            try webView.injectMRAIDForExpandContent(true)
        }
        catch {
            testError = error
        }
        
        XCTAssertNotNil(testError)
        XCTAssertTrue(testError?.localizedDescription.contains("Could not load mraid.js from library manager") ?? false)
    }
    
    func testLoadHTMLNil() {
        logToFile = .init()
        
        let webView = makeWebView()
        webView.loadHTML(nil, baseURL: nil, injectMraidJs: false)
        
        let log = Log.getLogFileAsString() ?? ""
        XCTAssertTrue(log.contains("Input HTML is nil"))
        XCTAssertEqual(webView.state, .loading)
        XCTAssertEqual(webView.mraidState, .notEnabled)
    }
    
    func testLoadHTMLEmpty() {
        let webView = makeWebView()
        webView.loadHTML("", baseURL:nil, injectMraidJs: false)
        
        XCTAssertEqual(webView.mraidState, .notEnabled)
        XCTAssertEqual(webView.state, .loading)
    }
    
    func testLoadHTMLValid() {
        let webView = makeWebView()
        webView.delegate = self
        
        self.expectationWebViewReadyToDisplay = expectation(description:"expectationWebViewReadyToDisplay")
        
        webView.loadHTML(self.testHTML, baseURL:nil, injectMraidJs: false)
        
        XCTAssertEqual(webView.mraidState, .notEnabled)
        XCTAssertEqual(webView.state, .loading)
        
        waitForExpectations(timeout: 5, handler:nil)
        XCTAssertEqual(webView.state, .loaded)
    }
    
    func testLoadHTMLGlobalQueue() {
        let webView = makeWebView()
        webView.delegate = self
        
        expectationWebViewReadyToDisplay = expectation(description:"expectationWebViewReadyToDisplay")
        
        logToFile = .init()
        webView.loadHTML(self.testHTML, baseURL:nil, injectMraidJs: false, currentThread: MockNSThread(mockIsMainThread: false))
        UtilitiesForTesting.checkLogContains("Attempting to loadHTML on background thread")
        
        XCTAssertEqual(webView.mraidState, .notEnabled)
        XCTAssertEqual(webView.state, .loading)
        
        waitForExpectations(timeout: 5, handler: { _ in
            XCTAssertEqual(webView.state, .loaded)
        })
    }
    
    func testLoadHTMLValidWithMRAID() {
        let webView = makeWebView()
        webView.delegate = self
        
        expectationWebViewReadyToDisplay = expectation(description:"expectationWebViewReadyToDisplay")
        
        webView.loadHTML(testHTML, baseURL:nil, injectMraidJs: true)
        
        XCTAssertEqual(webView.mraidState, .notEnabled)
        XCTAssertEqual(webView.state, .loading)
        
        waitForExpectations(timeout: 5, handler: { _ in
            XCTAssertEqual(webView.state, .loaded)
        })
        waitForMRAID(webView)
        XCTAssertEqual(webView.mraidState, .defaultState)
    }
    
    func testLoadHTMLValidWithInvalidMRAID() {
        let webView = makeWebView()
        webView.delegate = self
        
        expectationWebViewFailed = expectation(description: "expectationWebViewFailed")
        expectationWebViewFailed?.isInverted = true;
        
        expectationWebViewReadyToDisplay = expectation(description:"expectationWebViewReadyToDisplay")
        expectationWebViewReadyToDisplay?.isInverted = true;
        
        webView.libraryManager = nil
        webView.loadHTML(testHTML, baseURL:nil, injectMraidJs: true)
        
        XCTAssertEqual(webView.mraidState, .notEnabled)
        XCTAssertEqual(webView.state, .loading)
        
        waitForExpectations(timeout: 3)
    }
    
    // MARK: - MRAID
    
    func testMRAID_error() {
        let webView = makeWebView()
        webView.delegate = self
        
        webView.loadHTML(testHTML, baseURL:nil, injectMraidJs: true)
        
        // Note (YV): Looks like we can only check the log.
        // I've not figure out the Response to the error from web view
        logToFile = .init()
        
        webView.MRAID_error("test error", action: MRAIDAction.log.rawValue)
        
        let log = Log.getLogFileAsString() ?? ""
        
        XCTAssertTrue(log.contains("Action: [\(MRAIDAction.log.rawValue)] generated error with message [test error]"))
    }
    
    func testMRAID_getResizeProperties() {
        let webView = makeWebView()
        webView.delegate = self
        
        // MRAID.js not yet loaded -- expect nil
        
        let exp_nil = expectation(description:"expectationResizeProperties_nil")
        
        webView.MRAID_getResizeProperties(completionHandler: { properties in
            XCTAssertNil(properties)
            exp_nil.fulfill()
        })
        
        waitForExpectations(timeout: 3)
        
        // Wait explicitly for script injection before reading MRAID properties.
        webView.loadHTML("<html><body></body></html>", baseURL: nil, injectMraidJs: true)
        waitForMRAID(webView)
        
        let exp = expectation(description:"expectationResizeProperties")
        
        webView.MRAID_getResizeProperties(completionHandler: { properties in
            XCTAssertNotNil(properties)
            exp.fulfill()
        })
        
        waitForExpectations(timeout: 3)
    }
    
    func testMRAID_getResizePropertiesError() {
        let webView = makeWebView()
        webView.delegate = self
        
        // Do not initialize MRAID
        webView.loadHTML(testHTML, baseURL:nil, injectMraidJs: false)
        
        let exp = expectation(description:"expectationResizeProperties")
        
        webView.MRAID_getResizeProperties(completionHandler: { properties in
            XCTAssertNil(properties)
            exp.fulfill()
        })
        
        waitForExpectations(timeout: 3)
    }
    
    func testMRAID_getExpandProperties() {
        let webView = makeWebView()
        webView.delegate = self
        
        // MRAID.js not yet loaded -- expect nil
        
        let exp_nil = expectation(description:"expectationResizeProperties")
        
        webView.MRAID_getExpandProperties(completionHandler: { properties in
            XCTAssertNil(properties)
            exp_nil.fulfill()
        })
        
        waitForExpectations(timeout: 3)
        
        // Wait explicitly for script injection before reading MRAID properties.
        webView.loadHTML("<html><body></body></html>", baseURL: nil, injectMraidJs: true)
        waitForMRAID(webView)
        
        let exp = expectation(description:"expectationResizeProperties")
        
        webView.MRAID_getExpandProperties(completionHandler: { properties in
            XCTAssertNotNil(properties)
            exp.fulfill()
        })
        
        waitForExpectations(timeout: 3)
    }
    
    func testMRAID_getExpandPropertiesError() {
        let webView = makeWebView()
        webView.delegate = self
        
        // Do not initialize MRAID
        webView.loadHTML(testHTML, baseURL:nil, injectMraidJs: false)
        
        let exp = expectation(description:"expectationResizeProperties")
        
        webView.MRAID_getExpandProperties(completionHandler: { properties in
            XCTAssertNil(properties)
            exp.fulfill()
        })
        
        waitForExpectations(timeout: 3)
    }
    
    func testPrepareForMRAIDWithWindow() {
        runTestPrepareForMRAIDWithWindow(coppaValue: 0, coppaFlag: false)
        
        runTestPrepareForMRAIDWithWindow(coppaValue: 1, coppaFlag: true)
    }
    
    
    private func runTestPrepareForMRAIDWithWindow(coppaValue:Int, coppaFlag:Bool) {
        let frame = CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0)
        
        let targeting = Targeting.shared
        let webView = makeWebView(frame: frame, creativeModel: nil, targeting: targeting)
        webView.delegate = self
        
        let window: UIWindow = {
            if #available(iOS 13.0, *) {
                return UIWindow()
            } else {
                return UIWindow(frame: frame) // prevent CGRectZero
            }
        }()
        window.addSubview(webView)
        window.isHidden = false
        
        targeting.coppa = NSNumber(value: coppaValue)
        
        readyToDisplayBlock = {
            webView.prepareForMRAID(withRootViewController: UIViewController())
        }
        
        expectationCommandExecuted = expectation(description: "expectationCommandExecuted")
        
        webView.jsEvaluatingCompletion = { jsCommand, jsRes, error in
            if jsCommand == MRAIDJavascriptCommands.onExposureChange(Factory.createViewExposure(exposureFactor: 1, visibleRectangle: webView.bounds)) {
                self.expectationCommandExecuted?.fulfill()
            }
        }
        
        webView.loadHTML(testHTML, baseURL:nil, injectMraidJs: true)
        
        waitForExpectations(timeout: 5)
        
        let expectedMraidEnv = [
            "version": "3.0",
            "sdk": "prebid-mobile-sdk",
            "sdkVersion": Functions.sdkVersion,
            "appId": "com.apple.dt.xctest.tool",
            "ifa": ASIdentifierManager.shared().advertisingIdentifier.uuidString,
            "limitAdTracking": !ASIdentifierManager.shared().isAdvertisingTrackingEnabled,
            "coppa": coppaFlag,
        ] as? [String: NSObject]
        
        let mraidEnvExp = expectation(description: "MRAID_ENV received")
        
        webView.jsEvaluatingCompletion = nil
        webView.internalWebView.evaluateJavaScript("window.MRAID_ENV") { (response, error) in
            XCTAssertNil(error)
            XCTAssertEqual(response as? [String: NSObject], expectedMraidEnv)
            mraidEnvExp.fulfill()
        }
        
        waitForExpectations(timeout: 5)
    }
    
    func testMRAID_onViewableChangeTrue() {
        let webView = makeWebView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
        webView.delegate = self
        
        let commandBlock = {
            webView.MRAID_onExposureChange(Factory.createViewExposure(exposureFactor: 1, visibleRectangle: webView.bounds)) // < --- Test target
        }
        
        let jsEvaluationBlock: ((String?, Any?, Error?) -> Bool) = { jsCommand, jsRes, error in
            return jsCommand == MRAIDJavascriptCommands.onViewableChange(true)
        }
        
        checkJSEvaluating(webView: webView, commandBlock: commandBlock, evaluatingBlock: jsEvaluationBlock)
        waitForExpectations(timeout: 5)
    }
    
    func testMRAID_onExposureChangeTrue() {
        let webView = makeWebView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
        webView.delegate = self
        
        let commandBlock = {
            webView.MRAID_onExposureChange(Factory.createViewExposure(exposureFactor: 1, visibleRectangle: webView.bounds)) // < --- Test target
        }
        
        let jsEvaluationBlock: ((String?, Any?, Error?) -> Bool) = { jsCommand, jsRes, error in
            return jsCommand == MRAIDJavascriptCommands.onExposureChange(Factory.createViewExposure(exposureFactor: 1, visibleRectangle: webView.bounds))
        }
        
        checkJSEvaluating(webView: webView, commandBlock: commandBlock, evaluatingBlock: jsEvaluationBlock)
        waitForExpectations(timeout: 5)
    }
    
    func testMRAID_updatePlacementType() {
        let webView = makeWebView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
        webView.delegate = self
        
        let commandBlock = {
            webView.MRAID_updatePlacementType(MRAIDPlacementType.inline.rawValue) // < --- Test target
        }
        
        let jsEvaluationBlock: ((String?, Any?, Error?) -> Bool) = { jsCommand, jsRes, error in
            return jsCommand == MRAIDJavascriptCommands.updatePlacementType(MRAIDPlacementType.inline.rawValue)
        }
        
        checkJSEvaluating(webView: webView, commandBlock: commandBlock, evaluatingBlock: jsEvaluationBlock)
        waitForExpectations(timeout: 5)
    }
    
    func testAudioVolumeChange() {
        let webView = makeWebView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
        webView.delegate = self
        
        let volumeKeyPath = "outputVolume"
        let volumeChange:[NSKeyValueChangeKey : Any] = [.kindKey: 1, .newKey: "0.5"]
        
        let commandBlock = {
            webView.observeValue(forKeyPath: volumeKeyPath, of: nil, change: volumeChange, context: nil) // < --- Test target
        }
        
        let jsEvaluationBlock: ((String?, Any?, Error?) -> Bool) = { jsCommand, jsRes, error in
            return jsCommand == MRAIDJavascriptCommands.onAudioVolumeChange(50.0)
        }
        
        checkJSEvaluating(webView: webView, commandBlock: commandBlock, evaluatingBlock: jsEvaluationBlock)
        waitForExpectations(timeout: 7)
    }
    
    func testGetCurrentAppOrientationPortrait() {
        checkCurrentAppOrientation(.portrait, sends: "portrait")
    }

    func testGetCurrentAppOrientationLandscape() {
        checkCurrentAppOrientation(.landscapeLeft, sends: "landscape")
    }

    // The test bundle has no application, so the web view's window belongs to a screen-based scene
    // whose orientation is unknown, and the orientation comes from the injected application.
    private func checkCurrentAppOrientation(_ orientation: UIInterfaceOrientation, sends expected: String) {
        let mockApplication = MockUIApplication()
        mockApplication.pbmInterfaceOrientation = orientation
        Functions.application = mockApplication
        defer { Functions.application = nil }

        let frame = CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0)

        let webView = makeWebView(frame: frame)
        webView.delegate = self

        let window = UIWindow(frame: frame)
        window.addSubview(webView)
        window.isHidden = false

        readyToDisplayBlock = {
            webView.prepareForMRAID(withRootViewController: UIViewController())
        }

        expectationCommandExecuted = expectation(description: "expectationCommandExecuted")

        webView.jsEvaluatingCompletion = { jsCommand, jsRes, error in
            if jsCommand == MRAIDJavascriptCommands.updateCurrentAppOrientation(expected, locked: false) {
                self.expectationCommandExecuted?.fulfill()
            }
        }

        webView.loadHTML(testHTML, baseURL:nil, injectMraidJs: true)

        waitForExpectations(timeout: 7)
    }

    // iOS 27 posts no status bar notification when the interface rotates, so the web view learns
    // of it from its window scene's geometry. It tells the ad only once it has sent an
    // orientation, and only when the orientation has changed since.
    func testSceneGeometryChangeUpdatesAppOrientation() {
        let mockApplication = MockUIApplication()
        mockApplication.pbmInterfaceOrientation = .portrait
        Functions.application = mockApplication
        defer { Functions.application = nil }

        let webView = makeWebView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
        webView.delegate = self

        let portrait = MRAIDJavascriptCommands.updateCurrentAppOrientation("portrait", locked: false)
        let landscape = MRAIDJavascriptCommands.updateCurrentAppOrientation("landscape", locked: false)

        var orientationCommands: [String] = []
        let portraitSent = expectation(description: "portrait sent")
        let landscapeSent = expectation(description: "landscape sent")
        webView.jsEvaluatingCompletion = { jsCommand, _, _ in
            guard let jsCommand, jsCommand == portrait || jsCommand == landscape else {
                return
            }
            orientationCommands.append(jsCommand)
            if jsCommand == portrait {
                portraitSent.fulfill()
            } else {
                landscapeSent.fulfill()
            }
        }

        // Nothing has been sent to the ad yet.
        webView.onSceneGeometryChanged()

        readyToDisplayBlock = {
            webView.prepareForMRAID(withRootViewController: UIViewController())
        }
        webView.loadHTML(testHTML, baseURL: nil, injectMraidJs: true)
        wait(for: [portraitSent], timeout: 7)

        // The geometry changed without a rotation.
        webView.onSceneGeometryChanged()

        mockApplication.pbmInterfaceOrientation = .landscapeLeft
        webView.onSceneGeometryChanged()
        wait(for: [landscapeSent], timeout: 7)

        // Already sent.
        webView.onSceneGeometryChanged()

        let noMoreCommands = expectation(description: "no more orientation commands")
        noMoreCommands.isInverted = true
        wait(for: [noMoreCommands], timeout: 1)

        XCTAssertEqual(orientationCommands, [portrait, landscape])
    }
    
    // MARK: - Other
    
    func testUIApplicationDidChangeStatusBarOrientationNotification() {
        let webView = makeWebView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
        webView.delegate = self
        
        // Prepare
        
        expectationCommandExecuted = expectation(description: "expectationCommandExecuted")
        
        webView.jsEvaluatingCompletion = { jsCommand, jsRes, error in
            if jsCommand == MRAIDJavascriptCommands.updateMaxSize(Functions.deviceMaxSize) {
                self.expectationCommandExecuted?.fulfill();
            }
        }
        
        // Run
        
        webView.loadHTML(testHTML, baseURL:nil, injectMraidJs: false)
        readyToDisplayBlock = {
            webView.onInterfaceOrientationChanged()
        }
        
        waitForExpectations(timeout: 7)
    }
    
    func testLayoutSubviews() {
        let webView = makeWebView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
        webView.delegate = self
        
        let commandBlock = {
            webView.layoutSubviews() // < --- Test target
        }
        
        let jsEvaluationBlock: ((String?, Any?, Error?) -> Bool) = { jsCommand, jsRes, error in
            let res = MRAIDJavascriptCommands.updateCurrentPosition(webView.frame)
            return jsCommand == res
        }
        
        checkJSEvaluating(webView: webView, commandBlock: commandBlock, evaluatingBlock: jsEvaluationBlock)
        waitForExpectations(timeout: 5)
    }
    
    // MARK: - WebViewDelegate
    
    var viewControllerForPresentingModals: UIViewController? {
        return UIViewController()
    }
    
    func webViewReadyToDisplay(_ webView: WebView) {
        expectationWebViewReadyToDisplay?.fulfill()
        readyToDisplayBlock?()
    }
    
    func webView(_ webView: WebView, failedToLoadWithError error: Error) {
        expectationWebViewFailed?.fulfill()
    }
    
    func webView(_ webView: WebView, receivedClickthroughLink url: URL) {
        expectationWebViewShouldOpenExternalLink?.fulfill()
    }
    
    func webView(_ webView: WebView, receivedMRAIDLink url: URL) {
        expectationWebViewReceivedMRAIDLink?.fulfill()
    }
    
    func webView(_ webView: WebView, receivedRewardedEventLink url: URL) {}
    
    // MARK: - Check methods
    
    private func checkJSEvaluating( webView: WebView,
                                    commandBlock:@escaping (() -> Void),
                                    evaluatingBlock:@escaping ((String?, Any?, Error?) -> Bool),
                                    withMRAID: Bool = true) {
        // Prepare
        
        expectationCommandExecuted = expectation(description: "expectationCommandExecuted")
        
        webView.jsEvaluatingCompletion = { jsCommand, jsRes, error in
            if evaluatingBlock(jsCommand, jsRes, error) {
                self.expectationCommandExecuted?.fulfill()
            }
        }
        
        // Run
        
        webView.loadHTML(testHTML, baseURL:nil, injectMraidJs: withMRAID)
        readyToDisplayBlock = commandBlock
    }
}
