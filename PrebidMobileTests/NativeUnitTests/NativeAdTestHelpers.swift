/*   Copyright 2018-2019 Prebid.org, Inc.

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

class NativeAdExpirationDelegate: NSObject, NativeAdEventDelegate {
    let expireExpectation: XCTestExpectation
    var expireCallCount = 0
    weak var expiredAd: NativeAd?

    init(expireExpectation: XCTestExpectation) {
        self.expireExpectation = expireExpectation
    }

    func adDidExpire(ad: NativeAd) {
        expireCallCount += 1
        expiredAd = ad
        expireExpectation.fulfill()
    }
}

extension NativeAd {

    /// Creates the ad from a cached bid of 1.25, as the SDK does.
    static func makeForTesting(
        eventTrackers: [[String : Any]]? = nil,
        impTrackers: [String]? = nil,
        expireInterval: TimeInterval = CacheManager.cacheManagerExpireInterval
    ) throws -> NativeAd {
        var markup: [String : Any] = [
            "assets": [["title": ["text": "title"]]],
            "link": ["url": "https://t.example/click"]
        ]
        markup["eventtrackers"] = eventTrackers
        markup["imptrackers"] = impTrackers

        let bid: [String : Any] = [
            "id": "bid-id",
            "impid": "imp-id",
            "price": 1.25,
            "adm": try jsonString(markup)
        ]

        let cacheId = try XCTUnwrap(CacheManager.shared.save(content: jsonString(bid), expireInterval: expireInterval))
        return try XCTUnwrap(NativeAd.create(cacheId: cacheId))
    }

    private static func jsonString(_ object: [String : Any]) throws -> String {
        try XCTUnwrap(String(data: JSONSerialization.data(withJSONObject: object), encoding: .utf8))
    }
}
