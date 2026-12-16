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
import StoreKit

@_spi(PBMInternal) @testable import PrebidMobile

class PBMAbstractCreativeTest: XCTestCase, CreativeResolutionDelegate {
    
    var expectation:XCTestExpectation?
    var pbmAbstractCreative: AbstractCreativeImpl!
    let msgAbstractFunctionCalled = "Abstract function called"
    
    private var logToFile: LogToFileLock?
    
    override func setUp() {
        super.setUp()
        self.pbmAbstractCreative = AbstractCreativeImpl(creativeModel:CreativeModel(), transaction:UtilitiesForTesting.createEmptyTransaction())
        self.pbmAbstractCreative.creativeResolutionDelegate = self
    }
    
    override func tearDown() {
        logToFile = nil
        self.pbmAbstractCreative = nil;
        
        super.tearDown()
    }
    
    func testIsOpened() {
        XCTAssertFalse(self.pbmAbstractCreative.isOpened)
    }
    
    func testSetupViewBackground() {
        logToFile = .init()
        
        self.pbmAbstractCreative.setupView(withThread: MockNSThread(mockIsMainThread: false))
        
        UtilitiesForTesting.checkLogContains("Attempting to set up view on background thread")
    }
    
    func testModalManagerDidFinishPop() {
        logToFile = .init()
        let state = Factory.createModalState(view: WebView(),
                                             adConfiguration:AdConfiguration(),
                                             displayProperties:InterstitialDisplayProperties())
        self.pbmAbstractCreative.modalManagerDidFinishPop(state)
        let log = Log.getLogFileAsString() ?? ""
        XCTAssertTrue(log.contains(msgAbstractFunctionCalled))
    }

    func testModalManagerDidLeaveApp() {
        logToFile = .init()
        let state = Factory.createModalState(view: WebView(),
                                             adConfiguration:AdConfiguration(),
                                             displayProperties:InterstitialDisplayProperties())
        pbmAbstractCreative.modalManagerDidLeaveApp(state)
        let log = Log.getLogFileAsString() ?? ""
        XCTAssertTrue(log.contains(msgAbstractFunctionCalled))
    }
    
    func testOnResolutionCompleted() {
        expectation = self.expectation(description: "Expected downloadCompleted to be called")
        pbmAbstractCreative.isDownloaded = false
        pbmAbstractCreative.onResolutionCompleted()
        waitForExpectations(timeout: 4, handler: { _ in
            XCTAssertTrue(self.pbmAbstractCreative.isDownloaded)
        })
    }
    
    func testOnResolutionFailed() {
        self.expectation = self.expectation(description: "Expected downloadFailed to be called")
        pbmAbstractCreative.isDownloaded = false
        pbmAbstractCreative.onResolutionFailed(NSError(domain: "OpenXSDK", code: 123, userInfo: [:]))
        waitForExpectations(timeout: 4, handler: { _ in
            XCTAssertTrue(self.pbmAbstractCreative.isDownloaded)
        })
    }
    
    //MARK - PBMCreativeResolutionDelegate
    
    func creativeReady(_ creative: AbstractCreative) {
        expectation?.fulfill()
        XCTAssertTrue(creative.isDownloaded)
    }
    
    func creativeFailed(_ error: Error) {
        expectation?.fulfill()
        XCTAssertTrue(self.pbmAbstractCreative.isDownloaded)
    }
    
    //MARK - Open Measurement

    func testOpenMeasurement() {
        logToFile = .init()
        self.pbmAbstractCreative.createOpenMeasurementSession()
        UtilitiesForTesting.checkLogContains("Abstract function called")
    }

    //MARK - SKStoreProductViewControllerDelegate

    func testProductViewControllerDidFinish_notifiesDelegateAndCallsExitBlockOnce() {
        let delegate = MockCreativeViewDelegate()
        pbmAbstractCreative.creativeViewDelegate = delegate

        var clickthroughDidCloseCount = 0
        delegate.creativeClickthroughDidCloseHandler = { _ in
            clickthroughDidCloseCount += 1
        }

        var exitBlockCount = 0
        pbmAbstractCreative.skStoreProductViewControllerExitBlock = {
            exitBlockCount += 1
        }

        pbmAbstractCreative.clickthroughVisible = true

        let skadnController = SKStoreProductViewController()
        pbmAbstractCreative.productViewControllerDidFinish(skadnController)

        XCTAssertEqual(clickthroughDidCloseCount, 1)
        XCTAssertFalse(pbmAbstractCreative.clickthroughVisible)
        XCTAssertEqual(exitBlockCount, 1)
        XCTAssertNil(pbmAbstractCreative.skStoreProductViewControllerExitBlock,
                     "Exit block should be released after being called")

        // A repeated delegate callback must not fire the exit block again
        pbmAbstractCreative.productViewControllerDidFinish(skadnController)
        XCTAssertEqual(clickthroughDidCloseCount, 1)
        XCTAssertEqual(exitBlockCount, 1)
    }

    func testProductViewControllerDidFinish_completesDeferredCloseWhenClickthroughFlagConsumed() {
        logToFile = .init()

        let delegate = MockCreativeViewDelegate()
        pbmAbstractCreative.creativeViewDelegate = delegate

        var clickthroughDidCloseCount = 0
        delegate.creativeClickthroughDidCloseHandler = { _ in
            clickthroughDidCloseCount += 1
        }

        pbmAbstractCreative.clickthroughVisible = false
        pbmAbstractCreative.pendingModalStatePop = Factory.createModalState(
            view: WebView(),
            adConfiguration: AdConfiguration(),
            displayProperties: InterstitialDisplayProperties())

        let skadnController = SKStoreProductViewController()
        pbmAbstractCreative.productViewControllerDidFinish(skadnController)

        XCTAssertEqual(clickthroughDidCloseCount, 0)
        XCTAssertNil(pbmAbstractCreative.pendingModalStatePop)
        UtilitiesForTesting.checkLogContains(msgAbstractFunctionCalled)
    }

    func testHandleProductClickthrough_presentsOnTopmostViewController() {
        let rootVC = MockPresentedViewController()
        let modalVC = MockPresentedViewController()
        rootVC.presentVC = modalVC

        pbmAbstractCreative.viewControllerForPresentingModals = rootVC

        let handled = pbmAbstractCreative.handleProductClickthrough(
            URL(string: "https://example.com")!,
            productParams: [SKStoreProductParameterITunesItemIdentifier: "12345"],
            onExit: {}
        )

        XCTAssertTrue(handled)
        XCTAssertNotNil(pbmAbstractCreative.skStoreProductViewControllerExitBlock)

        let presentationExpectation = expectation(description: "SKStoreProductViewController presented from topmost view controller")
        DispatchQueue.main.async {
            XCTAssertTrue(modalVC.presentVC is SKStoreProductViewController)
            XCTAssertTrue(rootVC.presentVC === modalVC,
                          "Already presented view controller should not be replaced")
            XCTAssertTrue(self.pbmAbstractCreative.clickthroughVisible)
            presentationExpectation.fulfill()
        }
        waitForExpectations(timeout: 4)
    }

    func testHandleProductClickthrough_withoutViewController_returnsFalse() {
        logToFile = .init()

        pbmAbstractCreative.viewControllerForPresentingModals = nil

        let handled = pbmAbstractCreative.handleProductClickthrough(
            URL(string: "https://example.com")!,
            productParams: [SKStoreProductParameterITunesItemIdentifier: "12345"],
            onExit: {}
        )

        XCTAssertFalse(handled)
        XCTAssertNil(pbmAbstractCreative.skStoreProductViewControllerExitBlock)
    }
}

// An interstitial end card is shown over the video it follows. Closing it must dismiss the modal
// before the end card's pop reports the close, so the app can present again from its dismiss callback.
class PBMAbstractCreativeEndCardTest: XCTestCase {
    
    private let transaction = UtilitiesForTesting.createEmptyTransaction()
    
    func testInterstitialEndCardPopsAfterTheModalIsDismissed() throws {
        let adConfiguration = AdConfiguration()
        adConfiguration.isInterstitialAd = true
        let modalManager = ModalManager()
        let rootViewController = MockViewController()
        
        let video = makeCreative(adConfiguration: adConfiguration, isCompanionAd: false, modalManager: modalManager)
        let endCard = makeCreative(adConfiguration: adConfiguration, isCompanionAd: true, modalManager: modalManager)
        video.modalManagerDidFinishPopCallback = {
            XCTFail("The end card replaced the video's state, so the video's state should not pop")
        }
        
        video.showAsInterstitial(fromRootViewController: rootViewController, displayProperties: InterstitialDisplayProperties())
        drainMainQueue(timeout: 4)
        XCTAssertNotNil(modalManager.modalViewController)
        
        endCard.showAsInterstitial(fromRootViewController: rootViewController, displayProperties: InterstitialDisplayProperties())
        XCTAssertEqual(modalManager.modalStateStack.count, 1)
        drainMainQueue(timeout: 4)
        
        let endCardPopped = expectation(description: "The end card's state popped")
        endCard.modalManagerDidFinishPopCallback = {
            XCTAssertNil(modalManager.modalViewController, "The end card's state should pop after the modal has dismissed")
            endCardPopped.fulfill()
        }
        
        // The close button and mraid.close() both remove the end card's state this way.
        let dismissEndCard = try XCTUnwrap(endCard.dismissInterstitialModalState)
        dismissEndCard()
        
        waitForExpectations(timeout: 4)
    }
    
    func testOnlyAnInterstitialEndCardReplacesTheStateBelowIt() {
        let interstitial = AdConfiguration()
        interstitial.isInterstitialAd = true
        // An outstream video's end card after the user expanded the video to full screen.
        let expandedBanner = AdConfiguration()
        expandedBanner.forceInterstitialPresentation = NSNumber(value: true)
        
        let cases: [(adConfiguration: AdConfiguration, isCompanionAd: Bool, shouldReplace: Bool)] = [
            (interstitial, true, true),
            (interstitial, false, false),
            (expandedBanner, true, false),
        ]
        
        for testCase in cases {
            let modalManager = MockModalManager()
            var shouldReplace: Bool?
            modalManager.mock_pushModalClosure = { _, _, _, replace, _ in
                shouldReplace = replace
            }
            
            let creative = makeCreative(adConfiguration: testCase.adConfiguration,
                                        isCompanionAd: testCase.isCompanionAd,
                                        modalManager: modalManager)
            creative.showAsInterstitial(fromRootViewController: MockViewController(),
                                        displayProperties: InterstitialDisplayProperties())
            
            XCTAssertEqual(shouldReplace, testCase.shouldReplace,
                           "isCompanionAd: \(testCase.isCompanionAd), isInterstitialAd: \(testCase.adConfiguration.isInterstitialAd)")
        }
    }
    
    private func makeCreative(adConfiguration: AdConfiguration,
                              isCompanionAd: Bool,
                              modalManager: ModalManager) -> MockPBMAbstractCreative {
        let creativeModel = CreativeModel(adConfiguration: adConfiguration)
        creativeModel.isCompanionAd = isCompanionAd
        
        let creative = MockPBMAbstractCreative(creativeModel: creativeModel, transaction: transaction)
        creative.view = UIView()
        creative.modalManager = modalManager
        return creative
    }
    
}

// The end card of a video is a second creative of the same bid. Its events must not repeat the ones the video's
// creative has already reported for the bid: the bid's win, impression and billing, and the OM loaded and impression.
class PBMAbstractCreativeEndCardEventsTest: XCTestCase {
    
    private let winURL = "http://prebid-events/end-card-test/win"
    private let impURL = "http://prebid-events/end-card-test/imp"
    private let billingURL = "http://prebid-events/end-card-test/burl"
    
    func testEndCardDoesNotReportTheVideosLoadedAndImpressionToOM() {
        let transaction = UtilitiesForTesting.createEmptyTransaction()
        let measurementSession = RecordingMeasurementSession()
        transaction.measurementSession = measurementSession
        
        let video = makeCreative(isCompanionAd: false, transaction: transaction)
        video.onAdDisplayed()
        XCTAssertEqual(measurementSession.tracker.events, [.loaded, .impression])
        
        let endCard = makeCreative(isCompanionAd: true, transaction: transaction)
        endCard.onAdDisplayed()
        XCTAssertEqual(measurementSession.tracker.events, [.loaded, .impression],
                       "OM accepts loaded and impression once per session")
        
        // The end card's clicks are still reported in the video's session.
        endCard.eventManager.trackEvent(.companionClick)
        XCTAssertEqual(measurementSession.tracker.events, [.loaded, .impression, .companionClick])
    }
    
    func testEndCardDoesNotReportTheBidsWinImpressionAndBillingAgain() {
        let connection = PrebidServerConnection.shared
        let originalProtocolClasses = connection.protocolClasses
        connection.protocolClasses.append(MockServerURLProtocol.self)
        
        var requestCounts = [String: Int]()
        let lock = NSLock()
        let allReceived = expectation(description: "The win, imp and billing URLs were fired")
        allReceived.expectedFulfillmentCount = 3
        let rules = [winURL, impURL, billingURL].map { url in
            let rule = MockServerRule(fireAndForgetURLNeedle: url, connectionID: connection.internalID)
            rule.mockServerReceivedRequestHandler = { _ in
                lock.lock()
                let count = (requestCounts[url] ?? 0) + 1
                requestCounts[url] = count
                lock.unlock()
                if count == 1 {
                    allReceived.fulfill()
                }
            }
            return rule
        }
        MockServer.shared.resetRules(rules)
        addTeardownBlock {
            connection.protocolClasses = originalProtocolClasses
            MockServer.shared.reset()
        }
        
        let transaction = UtilitiesForTesting.createEmptyTransaction()
        transaction.bid = makeBid()
        
        // The transaction makes both creatives when the ad loads, and shows the end card after the video.
        let video = makeCreative(isCompanionAd: false, transaction: transaction)
        let endCard = makeCreative(isCompanionAd: true, transaction: transaction)
        video.onAdDisplayed()
        endCard.onAdDisplayed()
        
        wait(for: [allReceived], timeout: 5)
        
        // Give a repeated request time to arrive.
        let settled = expectation(description: "Settled")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { settled.fulfill() }
        wait(for: [settled], timeout: 3)
        
        lock.lock()
        defer { lock.unlock() }
        XCTAssertEqual(requestCounts, [winURL: 1, impURL: 1, billingURL: 1])
    }
    
    // MARK: - Helpers
    
    private func makeCreative(isCompanionAd: Bool, transaction: PrebidMobile.Transaction) -> AbstractCreativeImpl {
        let creativeModel = CreativeModel(adConfiguration: AdConfiguration())
        creativeModel.eventTracker = AdModelEventTracker(creativeModel: creativeModel, serverConnection: PrebidServerConnection())
        creativeModel.isCompanionAd = isCompanionAd
        // HTMLCreative: it adds the OM loaded event to the impression.
        return HTMLCreative(creativeModel: creativeModel, transaction: transaction)
    }
    
    private func makeBid() -> Bid {
        let rawBid = ORTBBid<ORTBBidExt>(bidID: "end-card-test", impid: "imp1", price: 1.5)
        rawBid.burl = billingURL
        rawBid.ext = .init()
        rawBid.ext?.prebid = .init()
        let events = ORTBExtPrebidEvents()
        events.win = winURL
        events.imp = impURL
        rawBid.ext?.prebid?.events = events
        return Bid(bid: rawBid)
    }
}

private class RecordingEventTracker: NSObject, EventTrackerProtocol {
    
    private(set) var events = [TrackingEvent]()
    
    func trackEvent(_ event: TrackingEvent) {
        events.append(event)
    }
    
    func trackVideoAdLoaded(_ parameters: VideoVerificationParameters) {}
    
    func trackStartVideo(duration: TimeInterval, volume: Double) {}
    
    func trackVolumeChanged(playerVolume: Double, deviceVolume: Double) {}
}

private class RecordingMeasurementSession: NSObject, OMSession {
    
    let tracker = RecordingEventTracker()
    
    var eventTracker: EventTrackerProtocol {
        tracker
    }
    
    func setupWebView(_ webView: UIView) {}
    
    func start() {}
    
    func addFriendlyObstruction(_ view: UIView, purpose: OpenMeasurementFriendlyObstructionPurpose) {}
}
