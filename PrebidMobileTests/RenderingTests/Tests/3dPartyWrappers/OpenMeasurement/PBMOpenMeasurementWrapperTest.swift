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

    // Creates a video session for the verifications of an ad and returns it with what was logged meanwhile.
    private func videoSession(for verificationParams: VideoVerificationParameters?) -> (session: OMSession?, log: String) {
        let measurement = OpenMeasurementWrapper()

        let mockLibraryManager = MockPrebidJSLibraryManager()
        mockLibraryManager.omsdkScript = "{}"
        measurement.libraryManager = mockLibraryManager

        return withExtendedLifetime(LogToFileLock()) {
            let session = measurement.initializeNativeVideoSession(UIView(), verificationParameters: verificationParams)

            return (session, Log.getLogFileAsString() ?? "")
        }
    }

    // The same for one verification resource, whose session must be created.
    private func logOfVideoSession(vendorKey: String?, params: String?, file: StaticString = #filePath, line: UInt = #line) -> String {
        let resource = VideoVerificationResource()
        resource.url = "https://example.com/omid.js"
        resource.vendorKey = vendorKey
        resource.params = params

        let verificationParams = VideoVerificationParameters()
        verificationParams.verificationResources.append(resource)

        let (session, log) = videoSession(for: verificationParams)
        XCTAssertNotNil(session, file: file, line: line)

        return log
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

    private let noScriptsMessage = "The video ad has no verification scripts"
    private let rejectedScriptsWarning = "None of the video ad's verification scripts can be loaded"

    // An ad without verifications is not measured, and there is nothing to warn about.
    func testVideoAdWithoutVerificationsLogsNoWarning() {
        for verificationParams in [nil, VideoVerificationParameters()] {
            let (session, log) = videoSession(for: verificationParams)

            XCTAssertNil(session)
            XCTAssertFalse(log.contains(rejectedScriptsWarning), "Log: \(log)")
        }
    }

    // An ad whose verifications are all rejected is not measured either, but its tag is broken.
    func testVideoAdWithOnlyRejectedVerificationsLogsAWarning() {
        let withoutURL = VideoVerificationResource()
        withoutURL.vendorKey = "vendor"

        let withInvalidURL = VideoVerificationResource()
        withInvalidURL.url = ""

        let verificationParams = VideoVerificationParameters()
        verificationParams.verificationResources = [withoutURL, withInvalidURL]

        let (session, log) = videoSession(for: verificationParams)

        XCTAssertNil(session)
        XCTAssertTrue(log.contains(rejectedScriptsWarning), "Log: \(log)")
        XCTAssertFalse(log.contains(noScriptsMessage), "Log: \(log)")
    }

    func testVideoAdSkipsUnsupportedAPIFramework() {
        let unsupported = VideoVerificationResource()
        unsupported.url = "https://example.com/other.js"
        unsupported.vendorKey = "vendor"
        unsupported.apiFramework = "other"

        let verificationParams = VideoVerificationParameters()
        verificationParams.verificationResources = [unsupported]

        let (session, log) = videoSession(for: verificationParams)

        XCTAssertNil(session)
        XCTAssertTrue(log.contains("Skipping OM Verification Resource with unsupported apiFramework: other"), "Log: \(log)")
        XCTAssertTrue(log.contains(rejectedScriptsWarning), "Log: \(log)")
    }

    func testVideoAdAcceptsOMIDCaseInsensitiveAndMissingAPIFramework() {
        for framework: String? in ["omid", "OMID", "Omid", nil, ""] {
            let resource = VideoVerificationResource()
            resource.url = "https://example.com/omid.js"
            resource.vendorKey = "vendor"
            resource.params = "p=1"
            resource.apiFramework = framework

            let verificationParams = VideoVerificationParameters()
            verificationParams.verificationResources = [resource]

            let (session, _) = videoSession(for: verificationParams)
            XCTAssertNotNil(session, "Expected session for apiFramework=\(String(describing: framework))")
        }
    }

    func testWrapperUnsupportedAndInlineOMIDDuplicateLoadsOMIDScriptOnce() throws {
        let vast = """
        <VAST version="4.1">
          <Ad id="inline-1">
            <InLine>
              <AdSystem>test</AdSystem>
              <AdVerifications>
                <Verification vendor="vendor">
                  <JavaScriptResource apiFramework="omid"><![CDATA[https://example.com/omid.js]]></JavaScriptResource>
                  <VerificationParameters><![CDATA[p=1]]></VerificationParameters>
                </Verification>
              </AdVerifications>
            </InLine>
          </Ad>
        </VAST>
        """
        let wrapperVast = """
        <VAST version="4.1">
          <Ad id="wrapper-1">
            <Wrapper>
              <AdSystem>test</AdSystem>
              <VASTAdTagURI><![CDATA[https://example.com/inline.xml]]></VASTAdTagURI>
              <AdVerifications>
                <Verification vendor="vendor">
                  <JavaScriptResource apiFramework="other"><![CDATA[https://example.com/omid.js]]></JavaScriptResource>
                  <VerificationParameters><![CDATA[p=1]]></VerificationParameters>
                </Verification>
              </AdVerifications>
            </Wrapper>
          </Ad>
        </VAST>
        """

        let parser = VastParser()
        let inlineResponse = parser.parseAdsResponse(Data(vast.utf8))
        let wrapperResponse = parser.parseAdsResponse(Data(wrapperVast.utf8))
        let wrapperAd = try XCTUnwrap(wrapperResponse?.vastAbstractAds.first as? VastWrapperAd)
        wrapperAd.vastResponse = inlineResponse

        let flattened = try XCTUnwrap(wrapperResponse?.flattenResponse())
        let inlineAd = try XCTUnwrap(flattened.first as? VastInlineAd)

        XCTAssertEqual(inlineAd.verificationParameters.verificationResources.count, 1)
        XCTAssertEqual(inlineAd.verificationParameters.verificationResources.first?.apiFramework, "omid")

        let (session, log) = videoSession(for: inlineAd.verificationParameters)
        XCTAssertNotNil(session)
        XCTAssertFalse(log.contains("Skipping OM Verification Resource"), "Log: \(log)")
        XCTAssertFalse(log.contains(noScriptsMessage), "Log: \(log)")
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
