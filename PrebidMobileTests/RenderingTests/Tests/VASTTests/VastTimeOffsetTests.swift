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
@_spi(PBMInternal) @testable import PrebidMobile

// The `skipoffset` of a Linear creative and the `offset` of a `progress` tracker:
// a time or, since VAST 3.0, a percentage of the creative's duration.
class VastTimeOffsetTests: XCTestCase {

    // MARK: - VastTimeOffset

    func testTimes() {
        XCTAssertEqual(VastTimeOffset("00:00:05"), .seconds(5))
        XCTAssertEqual(VastTimeOffset("00:01:05.250"), .seconds(65.25))
        XCTAssertEqual(VastTimeOffset("01:00:00"), .seconds(3600))

        // Values that are not VAST times are read as `VastParser.parseTimeInterval(_:)` reads them.
        XCTAssertEqual(VastTimeOffset("5"), .seconds(5))
        XCTAssertEqual(VastTimeOffset(""), .seconds(0))
    }

    func testPercentages() {
        XCTAssertEqual(VastTimeOffset("25%"), .percentage(25))
        XCTAssertEqual(VastTimeOffset("12.5%"), .percentage(12.5))
        XCTAssertEqual(VastTimeOffset(" 100 % "), .percentage(100))
        XCTAssertEqual(VastTimeOffset("0%"), .percentage(0))
    }

    func testInvalidValues() {
        XCTAssertNil(VastTimeOffset(nil))
        XCTAssertNil(VastTimeOffset("%"))
        XCTAssertNil(VastTimeOffset("abc%"))
        XCTAssertNil(VastTimeOffset("-10%"))
        XCTAssertNil(VastTimeOffset("nan%"))
        XCTAssertNil(VastTimeOffset("inf%"))
    }

    func testSecondsInDuration() {
        XCTAssertEqual(VastTimeOffset.seconds(5).seconds(inDuration: 30), 5)
        XCTAssertEqual(VastTimeOffset.percentage(25).seconds(inDuration: 30), 7.5)
        XCTAssertEqual(VastTimeOffset.percentage(100).seconds(inDuration: 30), 30)
    }

    // VAST 4.3, section 3.14.3: a percentage of an unknown duration may be ignored. It was 0 s.
    func testPercentageOfUnknownDuration() {
        XCTAssertNil(VastTimeOffset.percentage(25).seconds(inDuration: 0))
        XCTAssertEqual(VastTimeOffset.seconds(5).seconds(inDuration: 0), 5)
    }

    // MARK: - skipoffset

    func testSkipOffsetTime() throws {
        XCTAssertEqual(try parseLinear(skipOffset: "00:00:05", duration: "00:00:20").skipOffset, 5)
        XCTAssertEqual(try parseLinear(skipOffset: "00:00:05.500", duration: "00:00:20").skipOffset, 5.5)
    }

    // A percentage was read as that many seconds.
    func testSkipOffsetPercentageOfDuration() throws {
        XCTAssertEqual(try parseLinear(skipOffset: "25%", duration: "00:00:20").skipOffset, 5)
        XCTAssertEqual(try parseLinear(skipOffset: "50%", duration: "00:00:15.000").skipOffset, 7.5)
    }

    func testNoOrInvalidSkipOffset() throws {
        XCTAssertNil(try parseLinear(skipOffset: nil, duration: "00:00:20").skipOffset)
        XCTAssertNil(try parseLinear(skipOffset: "abc%", duration: "00:00:20").skipOffset)
        // A percentage of an unknown duration made the ad skippable at once.
        XCTAssertNil(try parseLinear(skipOffset: "25%", duration: "00:00:00").skipOffset)
    }

    // MARK: - progress offsets

    func testProgressTrackingURLsKeepTheirOffsets() throws {
        let linear = try parseLinear(skipOffset: nil, duration: "00:00:20", trackingEvents: """
            <Tracking event="progress" offset="00:00:05.500"><![CDATA[https://example.com/progress/time]]></Tracking>
            <Tracking event="progress" offset="50%"><![CDATA[https://example.com/progress/half]]></Tracking>
            <Tracking event="progress"><![CDATA[https://example.com/progress/no-offset]]></Tracking>
            <Tracking event="start"><![CDATA[https://example.com/start]]></Tracking>
            """)

        XCTAssertEqual(linear.vastTrackingEvents.progressTrackingURLs, [
            VastProgressTrackingURL(offset: .seconds(5.5), url: "https://example.com/progress/time"),
            VastProgressTrackingURL(offset: .percentage(50), url: "https://example.com/progress/half"),
        ])
        // The URLs stay listed under their event name as before.
        XCTAssertEqual(linear.vastTrackingEvents.trackingEvents["progress"]?.count, 3)
    }

    // Wrapper tracking events reach the InLine creative through `addTrackingEvents(_:)`.
    func testAddTrackingEventsCopiesProgressOffsets() {
        let wrapperEvents = VastTrackingEvents()
        wrapperEvents.addTrackingURL("https://example.com/wrapper", event: "progress", attributes: ["offset": "10%"])

        let inlineEvents = VastTrackingEvents()
        inlineEvents.addTrackingURL("https://example.com/inline", event: "progress", attributes: ["offset": "00:00:01"])
        inlineEvents.addTrackingEvents(wrapperEvents)

        XCTAssertEqual(inlineEvents.progressTrackingURLs, [
            VastProgressTrackingURL(offset: .seconds(1), url: "https://example.com/inline"),
            VastProgressTrackingURL(offset: .percentage(10), url: "https://example.com/wrapper"),
        ])
        XCTAssertEqual(inlineEvents.trackingEvents["progress"], ["https://example.com/inline", "https://example.com/wrapper"])
    }

    // MARK: - Helpers

    private func parseLinear(skipOffset: String?, duration: String, trackingEvents: String = "") throws -> VastCreativeLinear {
        let skipOffsetAttribute = skipOffset.map { " skipoffset=\"\($0)\"" } ?? ""
        let xml = """
        <VAST version="3.0">
          <Ad id="1">
            <InLine>
              <AdSystem>test</AdSystem>
              <AdTitle>t</AdTitle>
              <Creatives>
                <Creative>
                  <Linear\(skipOffsetAttribute)>
                    <Duration>\(duration)</Duration>
                    <TrackingEvents>\(trackingEvents)</TrackingEvents>
                    <MediaFiles>
                      <MediaFile delivery="progressive" type="video/mp4" width="640" height="480"><![CDATA[https://example.com/video.mp4]]></MediaFile>
                    </MediaFiles>
                  </Linear>
                </Creative>
              </Creatives>
            </InLine>
          </Ad>
        </VAST>
        """

        let response = try XCTUnwrap(VastParser().parseAdsResponse(Data(xml.utf8)))
        let ad = try XCTUnwrap(response.vastAbstractAds.first as? VastInlineAd)
        return try XCTUnwrap(ad.creatives.first as? VastCreativeLinear)
    }
}
