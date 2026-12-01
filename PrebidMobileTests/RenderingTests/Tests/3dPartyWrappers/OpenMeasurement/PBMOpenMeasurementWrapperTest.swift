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
import WebKit

@testable import PrebidMobile

let InvalidOMPartnerName = ""

class PBMOpenMeasurementWrapperTest: XCTestCase {
    
    func testInitialization() {
        let measurement = OpenMeasurementWrapper()
        XCTAssertNotNil(measurement.libraryManager)
    }
    
    func testLocalJSLib() {
        let measurement = OpenMeasurementWrapper()
        
        let mockLibraryManager = MockPrebidJSLibraryManager()
        mockLibraryManager.omsdkScript = "{}"
        measurement.libraryManager = mockLibraryManager
        
        let script = measurement.fetchOMSDKScript()
        XCTAssertNotNil(script)
    }
    
    func testInjectJSLib() {
        let testScript = "test JS"
        let measurement = OpenMeasurementWrapper()
        
        let mockLibraryManager = MockPrebidJSLibraryManager()
        mockLibraryManager.omsdkScript = testScript
        measurement.libraryManager = mockLibraryManager
        
        let html = "<html><\\html>"
        
        guard let htmlWithMeasurementJS = measurement.injectJSLib(html, error: nil) else {
            XCTFail()
            return
        }
        
        XCTAssertNotNil(htmlWithMeasurementJS.range(of: testScript))
    }
    
    func testInitWebViewSession() {
        let measurement = OpenMeasurementWrapper()
        let session = measurement.initializeWebViewSession(WKWebView(), contentUrl: nil)
        
        XCTAssertNotNil(session)
    }
    
    func testInitWebViewSessionWithoutCredentials() {
        let measurement = OpenMeasurementWrapper(partnerName: InvalidOMPartnerName)
        let session = measurement.initializeWebViewSession(WKWebView(), contentUrl: nil)
        
        XCTAssertNil(session)
    }
    
    func testInitNativeVideoSession() {
        let measurement = OpenMeasurementWrapper()
        
        let mockLibraryManager = MockPrebidJSLibraryManager()
        mockLibraryManager.omsdkScript = "{}"
        measurement.libraryManager = mockLibraryManager
        
        // No js lib - fail
        XCTAssertNil(measurement.initializeNativeVideoSession(UIView(), verificationParameters:nil))
        
        mockLibraryManager.omsdkScript = ""
        
        // Empty resources - fail
        XCTAssertNil(measurement.initializeNativeVideoSession(UIView(), verificationParameters:nil))
        
        // Still empty resources - fail
        XCTAssertNil(measurement.initializeNativeVideoSession(UIView(), verificationParameters:VideoVerificationParameters()))
        
        let verificationParams = VideoVerificationParameters()
        verificationParams.verificationResources.append(VideoVerificationResource())
        
        // Still empty resources - fail
        XCTAssertNil(measurement.initializeNativeVideoSession(UIView(), verificationParameters:verificationParams))
        
        verificationParams.verificationResources.removeLast()
        let resource = VideoVerificationResource()
        resource.url = "openx.com"
        resource.vendorKey = "OpenX"
        resource.params = "no params"
        verificationParams.verificationResources.append(resource)
        
        // Resources fine but js is empty - fail
        XCTAssertNil(measurement.initializeNativeVideoSession(UIView(), verificationParameters:verificationParams))
        
        mockLibraryManager.omsdkScript = "{}"
        XCTAssertNotNil(measurement.initializeNativeVideoSession(UIView(), verificationParameters:verificationParams))
    }
    
    func testInitNativeVideoSessionWithResourceWithoutParameters() {
        let measurement = OpenMeasurementWrapper()

        let mockLibraryManager = MockPrebidJSLibraryManager()
        mockLibraryManager.omsdkScript = "{}"
        measurement.libraryManager = mockLibraryManager

        // VerificationParameters is optional in VAST
        let resource = VideoVerificationResource()
        resource.url = "https://example.com/omid.js"
        resource.vendorKey = "vendor"

        let verificationParams = VideoVerificationParameters()
        verificationParams.verificationResources.append(resource)

        XCTAssertNotNil(measurement.initializeNativeVideoSession(UIView(), verificationParameters: verificationParams))
    }

    private let droppedParametersWarning = "OM verification parameters are not passed because the Verification has no vendor"

    // Creates a video session for one verification resource and returns what was logged meanwhile.
    private func logOfVideoSession(vendorKey: String?, params: String?, file: StaticString = #filePath, line: UInt = #line) -> String {
        let measurement = OpenMeasurementWrapper()

        let mockLibraryManager = MockPrebidJSLibraryManager()
        mockLibraryManager.omsdkScript = "{}"
        measurement.libraryManager = mockLibraryManager

        let resource = VideoVerificationResource()
        resource.url = "https://example.com/omid.js"
        resource.vendorKey = vendorKey
        resource.params = params

        let verificationParams = VideoVerificationParameters()
        verificationParams.verificationResources.append(resource)

        return withExtendedLifetime(LogToFileLock()) {
            let session = measurement.initializeNativeVideoSession(UIView(), verificationParameters: verificationParams)
            XCTAssertNotNil(session, file: file, line: line)

            return Log.getLogFileAsString() ?? ""
        }
    }

    // OM SDK takes parameters only together with a vendor, so the script is loaded without them. The tag is broken: say so.
    func testResourceWithParametersButNoVendorIsLoadedWithAWarning() {
        for vendorKey in [nil, ""] as [String?] {
            let log = logOfVideoSession(vendorKey: vendorKey, params: "p=1")

            XCTAssertTrue(log.contains(droppedParametersWarning), "vendorKey: \(String(describing: vendorKey)), log: \(log)")
            XCTAssertTrue(log.contains("https://example.com/omid.js"), "The warning names the script. Log: \(log)")
        }
    }

    func testResourceWithoutParametersIsLoadedWithoutAWarning() {
        for params in [nil, ""] as [String?] {
            let log = logOfVideoSession(vendorKey: "vendor", params: params)

            XCTAssertFalse(log.contains(droppedParametersWarning), "params: \(String(describing: params)), log: \(log)")
        }
    }

    func testInitNativeVideoSessionHappyPath() {
        let measurement = OpenMeasurementWrapper()
        
        let mockLibraryManager = MockPrebidJSLibraryManager()
        mockLibraryManager.omsdkScript = "{}"
        measurement.libraryManager = mockLibraryManager
        
        let verificationParams = VideoVerificationParameters()
        let resource = VideoVerificationResource()
        resource.url = "openx.com"
        resource.vendorKey = "OpenX"
        resource.params = "no params"
        verificationParams.verificationResources.append(resource)
        
        let session = measurement.initializeNativeVideoSession(UIView(), verificationParameters:verificationParams)
        
        XCTAssertNotNil(session)
    }
    
    func testInitNativeVideoSessionWithoutCredentials() {
        let measurement = OpenMeasurementWrapper(partnerName: InvalidOMPartnerName)
        
        let mockLibraryManager = MockPrebidJSLibraryManager()
        mockLibraryManager.omsdkScript = "{}"
        measurement.libraryManager = mockLibraryManager
        
        let verificationParams = VideoVerificationParameters()
        let resource = VideoVerificationResource()
        resource.url = "openx.com"
        resource.vendorKey = "OpenX"
        resource.params = "no params"
        verificationParams.verificationResources.append(resource)
        
        let session = measurement.initializeNativeVideoSession(UIView(), verificationParameters:verificationParams)
        
        XCTAssertNil(session)
    }
    
    func testInitEventTrackerForSessions() {
        let measurement = OpenMeasurementWrapper()
        
        let mockLibraryManager = MockPrebidJSLibraryManager()
        mockLibraryManager.omsdkScript = "{}"
        measurement.libraryManager = mockLibraryManager
        
        let verificationParams = VideoVerificationParameters()
        let resource = VideoVerificationResource()
        resource.url = "openx.com"
        resource.vendorKey = "OpenX"
        resource.params = "no params"
        verificationParams.verificationResources.append(resource)
        
        let nativeVideoSession = measurement.initializeNativeVideoSession(UIView(), verificationParameters:verificationParams)
        
        XCTAssertNotNil(nativeVideoSession)
        XCTAssertNotNil(nativeVideoSession?.eventTracker)
        
        let webViewSession = measurement.initializeWebViewSession(WKWebView(), contentUrl: nil)
        
        XCTAssertNotNil(webViewSession)
        XCTAssertNotNil(webViewSession?.eventTracker)
    }
    
    func testInjectJSLibReportsMissingScript() {
        let measurement = OpenMeasurementWrapper()
        
        let mockLibraryManager = MockPrebidJSLibraryManager()
        mockLibraryManager.omsdkScript = nil
        measurement.libraryManager = mockLibraryManager
        
        var error: NSError?
        XCTAssertNil(measurement.injectJSLib("<html></html>", error: &error))
        XCTAssertNotNil(error)
    }
}
