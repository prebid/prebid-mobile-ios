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

import UIKit
import XCTest
@_spi(PBMInternal) @testable import PrebidMobile

class TestFunctions: XCTestCase {
    
    // Source: https://github.com/semver/semver/issues/232
    let versionValidatorRegExpr = "^(0|[1-9]\\d*)\\.(0|[1-9]\\d*)\\.(0|[1-9]\\d*)(-(0|[1-9]\\d*|\\d*[a-zA-Z-][0-9a-zA-Z-]*)(\\.(0|[1-9]\\d*|\\d*[a-zA-Z-][0-9a-zA-Z-]*))*)?(\\+[0-9a-zA-Z-]+(\\.[0-9a-zA-Z-]+)*)?$"

    func testAttemptToOpenURL() {
        
        let url = URL(string:"foo://bar")!
        let mockUIApplication = MockUIApplication()
        
        let expectation = self.expectation(description: "expected MockUIApplication.openURL to fire")
        mockUIApplication.openURLClosure = { _ in
            expectation.fulfill()
            return true
        }
        
        Functions.attemptToOpen(url, pbmUIApplication: mockUIApplication)
        
        self.waitForExpectations(timeout: 1.0, handler:nil)
    }
    
    
    func testClampInt() {
        
        var expected:Int
        var actual:Int
        
        //Simple
        expected = 5
        actual = Functions.clampInt(5, lowerBound:1, upperBound:10)
        XCTAssert(expected == actual)
        
        //Lower than lowBound
        expected = 1
        actual = Functions.clampInt(0, lowerBound:1, upperBound:10)
        XCTAssert(expected == actual)
        
        //Higher than upperBound
        expected = 10
        actual = Functions.clampInt(1000, lowerBound:1, upperBound:10)
        XCTAssert(expected == actual)

        //Equal to upperBound
        expected = 10
        actual = Functions.clampInt(10, lowerBound:1, upperBound:10)
        XCTAssert(expected == actual)
        
        //Equal to lowerBound
        expected = 1
        actual = Functions.clampInt(1, lowerBound:1, upperBound:10)
        XCTAssert(expected == actual)
        
        //////////////////
        //Negative Numbers
        //////////////////
        
        //Simple
        expected = -5
        actual = Functions.clampInt(-5, lowerBound:-10, upperBound:-1)
        XCTAssert(expected == actual)
        
        //Lower than lowBound
        expected = -10
        actual = Functions.clampInt(-1000, lowerBound:-10, upperBound:-1)
        XCTAssert(expected == actual)

        //Higher than upperBound
        expected = -1
        actual = Functions.clampInt(1000, lowerBound:-10, upperBound:-1)
        XCTAssert(expected == actual)
        
        //Equal to lowerBound
        expected = -10
        actual = Functions.clampInt(-10, lowerBound:-10, upperBound:-1)
        XCTAssert(expected == actual)

        //Equal to upperBound
        expected = -1
        actual = Functions.clampInt(-1, lowerBound:-10, upperBound:-1)
        XCTAssert(expected == actual)
    }
    
    func testClampDouble() {
        
        var expected:Double
        var actual:Double
        
        //Simple
        expected = 5.1
        actual = Functions.clamp(5.1, lowerBound:1.1, upperBound:10.1)
        XCTAssert(expected == actual)
        
        //Lower than lowBound
        expected = 1.1
        actual = Functions.clamp(0.1, lowerBound:1.1, upperBound:10.1)
        XCTAssert(expected == actual)
        
        //Higher than upperBound
        expected = 10.1
        actual = Functions.clamp(1000.1, lowerBound:1.1, upperBound:10.1)
        XCTAssert(expected == actual)
        
        //Equal to upperBound
        expected = 10.1
        actual = Functions.clamp(10.1, lowerBound:1.1, upperBound:10.1)
        XCTAssert(expected == actual)
        
        //Equal to lowerBound
        expected = 1.1
        actual = Functions.clamp(1.1, lowerBound:1.1, upperBound:10.1)
        XCTAssert(expected == actual)
        
        //////////////////
        //Negative Numbers
        //////////////////
        
        //Simple
        expected = -5.1
        actual = Functions.clamp(-5.1, lowerBound:-10.1, upperBound:-1.1)
        XCTAssert(expected == actual)
        
        //Lower than lowBound
        expected = -10.1
        actual = Functions.clamp(-1000.1, lowerBound:-10.1, upperBound:-1.1)
        XCTAssert(expected == actual)
        
        //Higher than upperBound
        expected = -1.1
        actual = Functions.clamp(1000.1, lowerBound:-10.1, upperBound:-1.1)
        XCTAssert(expected == actual)
        
        //Equal to lowerBound
        expected = -10.1
        actual = Functions.clamp(-10.1, lowerBound:-10.1, upperBound:-1.1)
        XCTAssert(expected == actual)
        
        //Equal to upperBound
        expected = -1.1
        actual = Functions.clamp(-1.1, lowerBound:-10.1, upperBound:-1.1)
        XCTAssert(expected == actual)
    }
    
    
    func testDictionaryFromDataWithEmptyData() {

        do {
            try _ = Functions.dictionaryFromData(Data())
        } catch {
            return
        }
        
        XCTFail("Expected an error ")
    }
    
    func testDictionaryFromDataWithLocalData() {
        
        let files = ["ACJBanner.json", "ACJSingleAdWithoutSDKParams.json"]
        
        for file in files {
            
            guard let data = UtilitiesForTesting.loadFileAsDataFromBundle(file) else {
                XCTFail("could not load \(file)")
                continue
            }

            guard let jsonDict = try? Functions.dictionaryFromData(data) else {
                XCTFail()
                return
            }
            
            XCTAssert(jsonDict.keys.count > 0)
        }
    }
    
    func testDictionaryFromJSONString() {
        let jsonString = UtilitiesForTesting.loadFileAsStringFromBundle("ACJBanner.json")!
        
        guard let dict = try? Functions.dictionaryFromJSONString(jsonString) else {
            XCTFail()
            return
        }
        
        guard let ads = dict["ads"] as? JsonDictionary else {
            XCTFail()
            return
        }

        guard let adunits = ads["adunits"] as? [JsonDictionary] else {
            XCTFail()
            return
        }
        
        guard let firstAdUnit = adunits.first else {
            XCTFail()
            return
        }
        
        guard let auid = firstAdUnit["auid"] as? String else {
            XCTFail()
            return
        }
        
        XCTAssert(auid == "1610810552")
    }

    func testInfoPlistValue() {
        
        //Basic tests
        var result = Functions.infoPlistValue("CFBundleExecutable")
        XCTAssert(result?.PBMdoesMatch("PrebidMobile") == true, "Got \(String(describing: result))")
        
        result = Functions.infoPlistValue("CFBundleIdentifier")
        XCTAssert(result?.PBMdoesMatch("org.prebid.mobile") == true, "Got \(String(describing: result))")
        
        //Version number should start and end with an unbroken string of numbers or periods.
        result = Functions.infoPlistValue("CFBundleShortVersionString")
        XCTAssert(result?.PBMdoesMatch(versionValidatorRegExpr) == true, "Got \(String(describing: result))")
        
        //Expected failures
        result = Functions.infoPlistValue("DERP")
        XCTAssert(result?.PBMdoesMatch("^[0-9\\.]+$") == nil, "Got \(String(describing: result))")
        
        result = Functions.infoPlistValue("aklhakfhadlskfhlkahf")
        XCTAssert(result == nil, "Got \(String(describing: result))")
    }
    
    func testsdkVersion() {
        let version = PrebidConstants.PREBID_VERSION
        XCTAssert(version.count > 0)
        XCTAssert(version.PBMdoesMatch(versionValidatorRegExpr) == true, "Got \(String(describing: version))")
    }
    
    func testStatusBarHeight() {

        let mockApplication = MockUIApplication()

        // Visible status bar in portrait (the mock's default frame is 1x2).
        XCTAssertEqual(Functions.statusBarHeight(application: mockApplication), 2.0)

        // In landscape the frame is wide and short, because the scene's coordinates follow the
        // interface orientation; the height is still the bar's thickness, not its length.
        mockApplication.pbmInterfaceOrientation = .landscapeLeft
        mockApplication.pbmStatusBarFrame = CGRect(x: 0.0, y: 0.0, width: 1180.0, height: 24.0)
        XCTAssertEqual(Functions.statusBarHeight(application: mockApplication), 24.0)

        // A hidden status bar has a zero frame.
        mockApplication.pbmStatusBarFrame = .zero
        XCTAssertEqual(Functions.statusBarHeight(application: mockApplication), 0.0)

        // A null frame, what `UIApplication.statusBarFrame` returns on iOS 27, has no height either.
        mockApplication.pbmStatusBarFrame = .null
        XCTAssertEqual(Functions.statusBarHeight(application: mockApplication), 0.0)
    }

    // The no-argument overload must resolve through the `Functions.application`
    // injection seam before falling back to the real shared application.
    func testStatusBarHeightUsesInjectedApplication() {
        let mockApplication = MockUIApplication()
        mockApplication.pbmStatusBarFrame = CGRect(x: 0.0, y: 0.0, width: 3.0, height: 4.0)

        Functions.application = mockApplication
        defer { Functions.application = nil }

        XCTAssertEqual(Functions.statusBarHeight, 4.0)

        mockApplication.pbmStatusBarFrame = .zero
        XCTAssertEqual(Functions.statusBarHeight, 0.0)
    }

    // `safeAreaInsets` resolves through the same `Functions.application` seam as
    // `statusBarHeight`, and `deviceMaxSize` subtracts what it returns.
    func testSafeAreaInsetsUsesInjectedApplication() {
        let keyWindow = MockKeyWindow()
        keyWindow.mockSafeAreaInsets = UIEdgeInsets(top: 11.0, left: 5.0, bottom: 7.0, right: 3.0)

        let mockApplication = MockUIApplication()
        mockApplication.pbmKeyWindow = keyWindow
        mockApplication.pbmStatusBarFrame = CGRect(x: 0.0, y: 0.0, width: 3.0, height: 4.0)

        Functions.application = mockApplication
        defer { Functions.application = nil }

        XCTAssertEqual(Functions.safeAreaInsets, keyWindow.mockSafeAreaInsets)

        let screenSize = Functions.deviceScreenSize
        XCTAssertEqual(Functions.deviceMaxSize,
                       CGSize(width:  screenSize.width  - 5.0 - 3.0,
                              height: screenSize.height - 4.0 - 11.0 - 7.0))
    }

    // An application with no key window contributes no insets rather than crashing —
    // the shape of the host-less case, where the SDK resolves no application at all.
    func testSafeAreaInsetsWithoutKeyWindow() {
        let mockApplication = MockUIApplication()
        mockApplication.pbmKeyWindow = nil

        Functions.application = mockApplication
        defer { Functions.application = nil }

        XCTAssertEqual(Functions.safeAreaInsets, .zero)
    }

    // `safeAreaInsets` and its caller `deviceMaxSize` must stay reachable when the
    // SDK runs without an application host, where `UIApplication.shared` is nil.
    // The test bundle has no app host, so nothing is resolved and the insets are zero.
    func testSafeAreaInsetsWithoutApplicationHost() {
        XCTAssertNil(Functions.application)
        XCTAssertNil(Functions.sharedApplication)
        XCTAssertEqual(Functions.safeAreaInsets, .zero)
        XCTAssertEqual(Functions.deviceMaxSize, Functions.deviceScreenSize)
    }

    // MARK: Dispatch time

    // The explicit-startTime branch converts to mach ticks, so a round trip through
    // `mach_timebase_info` must come back out as the requested nanosecond delay. This is
    // the invariant the 1:1-timebase simulator hides and arm64 devices (125/3) break.
    func testDispatchTimeAfterTimeIntervalWithExplicitStartTime() {
        var timebase = mach_timebase_info_data_t()
        XCTAssertEqual(mach_timebase_info(&timebase), KERN_SUCCESS)
        XCTAssertNotEqual(timebase.numer, 0)

        let startTime: UInt64 = 1_000_000_000
        let deadline = Functions.dispatchTimeAfterTimeInterval(1.0, startTime: startTime)
        XCTAssertGreaterThan(deadline, startTime)

        let ticks = deadline - startTime
        let nanoseconds = ticks * UInt64(timebase.numer) / UInt64(timebase.denom)
        XCTAssertEqual(Double(nanoseconds),
                       Double(NSEC_PER_SEC),
                       accuracy: Double(NSEC_PER_SEC) / 1000.0)
    }

    // A negative interval must land in the past, not wrap around to near-UInt64.max.
    func testDispatchTimeAfterTimeIntervalWithNegativeInterval() {
        let startTime: UInt64 = 1_000_000_000
        let deadline = Functions.dispatchTimeAfterTimeInterval(-1.0, startTime: startTime)
        XCTAssertLessThan(deadline, startTime)
    }

    // Underflow clamps at DISPATCH_TIME_NOW (0) rather than wrapping.
    func testDispatchTimeAfterTimeIntervalUnderflowClampsToNow() {
        XCTAssertEqual(Functions.dispatchTimeAfterTimeInterval(-1.0, startTime: 1_000), 0)
    }

    func testDispatchTimeAfterTimeIntervalWithForeverStartTime() {
        XCTAssertEqual(Functions.dispatchTimeAfterTimeInterval(1.0, startTime: UInt64.max),
                       UInt64.max)
    }

    // Non-finite and out-of-range intervals saturate instead of trapping. The deadline
    // must land at the ceiling, not merely somewhere above `startTime`: a wrapping
    // multiplication in the tick conversion would also produce "greater than startTime",
    // just with a tiny, wrong delay.
    func testDispatchTimeAfterTimeIntervalWithNonFiniteIntervals() {
        let startTime: UInt64 = 1_000_000_000
        let aCentury: TimeInterval = 100.0 * 365.0 * 24.0 * 60.0 * 60.0

        // A saturated deadline lands ~292 years out; a wrapped one lands next to
        // `startTime`. A century is the floor between the two. `DispatchTime` does the
        // seconds → ticks conversion, so the bound holds on any `mach_timebase_info`
        // rather than only the simulator's 1:1.
        let now = DispatchTime.now()
        let aCenturyInTicks = (now + aCentury).rawValue - now.rawValue

        XCTAssertEqual(Functions.dispatchTimeAfterTimeInterval(.nan, startTime: startTime),
                       startTime)
        XCTAssertGreaterThan(
            Functions.dispatchTimeAfterTimeInterval(.infinity, startTime: startTime),
            startTime + aCenturyInTicks
        )
        XCTAssertEqual(Functions.dispatchTimeAfterTimeInterval(-.infinity, startTime: startTime), 0)
        XCTAssertGreaterThan(
            Functions.dispatchTimeAfterTimeInterval(.greatestFiniteMagnitude, startTime: startTime),
            startTime + aCenturyInTicks
        )

        // The DISPATCH_TIME_NOW branch shares the same guards: NaN means no delay, and an
        // infinite interval must still be far in the future rather than wrapped to near-now.
        let before = DispatchTime.now().rawValue
        let nanDeadline = Functions.dispatchTimeAfterTimeInterval(.nan)
        let after = DispatchTime.now().rawValue
        XCTAssertGreaterThanOrEqual(nanDeadline, before)
        XCTAssertLessThanOrEqual(nanDeadline, after)

        XCTAssertGreaterThan(Functions.dispatchTimeAfterTimeInterval(.infinity),
                             (DispatchTime.now() + aCentury).rawValue)
    }

    func testDispatchTimeAfterTimeIntervalFromNow() {
        let deadline = Functions.dispatchTimeAfterTimeInterval(10.0)
        XCTAssertGreaterThan(deadline, DispatchTime.now().rawValue)
    }

    // MARK: JSON

    func testDictionaryFromDataWithInvalidData() {
        
        let data = UtilitiesForTesting.loadFileAsDataFromBundle("mraid.js")!

        var dict: JsonDictionary?
        do {
            dict = try Functions.dictionaryFromData(data)
            XCTFail("Test method should throw exception")
        }
        catch {
            // The ObjC original wrapped the parse failure in its own PBMError
            // ("Could not convert json data to jsonObject:"); the Swift port lets
            // JSONSerialization's error propagate unwrapped. Assert on domain/code rather
            // than the message, which is localized.
            let nsError = error as NSError
            XCTAssertEqual(nsError.domain, NSCocoaErrorDomain)
            XCTAssertEqual(nsError.code, 3840) // JSON parse failure
        }
        
        XCTAssertNil(dict)
    }
    
    func testDictionaryFromDataWithInvalidJSON() {
        
        let data = "[\"A\", \"B\", \"C\"]".data(using: .utf8)!

        var dict: JsonDictionary?
        do {
            dict = try Functions.dictionaryFromData(data)
            XCTFail("Test method should throw exception")
        }
        catch {
            // Well-formed JSON whose top-level element is an array. ObjC said
            // "Could not cast jsonObject to JsonDictionary:"; the Swift port reworded it.
            XCTAssertTrue(error.localizedDescription.contains("Invalid JSON data"),
                          "unexpected error: \(error.localizedDescription)")
        }
        
        XCTAssertNil(dict)
    }
    
    func testDictionaryFromData() {
        
        let data = "{\"key\" : \"value\"}".data(using: .utf8)!
        
        let dict = try! Functions.dictionaryFromData(data)
        
        XCTAssertEqual(dict["key"] as! String, "value")
    }
    
    func testToStringJsonDictionaryWithInvalidJSON() {
        let jsonDict: JsonDictionary = ["test" : UIImage()]
        
        var jsonString: String?
        do {
            jsonString = try Functions.toStringJsonDictionary(jsonDict)
            XCTFail("Test method should throw exception")
        }
        catch {
            XCTAssert(error.localizedDescription.contains("Not valid JSON object:"))
        }
        
        XCTAssertNil(jsonString)
    }
    
    func testExtractVideoAdParamsFromTheURLString() {
        let urlCorrectString = "http://mobile-d.openx.net/v/1.0/av?auid=540851203"
        let resultDict = Functions.extractVideoAdParams(fromURLString: urlCorrectString, forKeys: ["auid"])
        XCTAssertEqual(resultDict["domain"], "mobile-d.openx.net")
        XCTAssertEqual(resultDict["auid"], "540851203")
        
        let urlIncorrectString = "http./mobile-d.openx.net.auid.540851203"
        let resultDict2 = Functions.extractVideoAdParams(fromURLString: urlIncorrectString, forKeys: ["auid"])
        XCTAssertNil(resultDict2["domain"])
        XCTAssertNil(resultDict2["auid"])
    }
}
