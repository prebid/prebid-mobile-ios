/*   Copyright 2026 Prebid.org, Inc.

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

class OneTimeClaimTests: XCTestCase {

    func testOnlyTheFirstClaimSucceeds() {
        let claim = OneTimeClaim()

        XCTAssertTrue(claim.claim())
        XCTAssertFalse(claim.claim())
        XCTAssertFalse(claim.claim())
    }

    func testEachInstanceIsClaimedOnItsOwn() {
        let first = OneTimeClaim()
        let second = OneTimeClaim()

        XCTAssertTrue(first.claim())
        XCTAssertTrue(second.claim())
    }

    // A fetch's timeout runs on the main queue and its response on the requester's queue.
    func testConcurrentClaimsSucceedOnce() {
        for _ in 0..<100 {
            let claim = OneTimeClaim()
            let successes = OneTimeClaimSuccessCounter()

            DispatchQueue.concurrentPerform(iterations: 8) { _ in
                if claim.claim() {
                    successes.increment()
                }
            }

            XCTAssertEqual(successes.value, 1)
        }
    }
}

private final class OneTimeClaimSuccessCounter {

    private let lock = NSLock()
    private var count = 0

    var value: Int {
        lock.withLock { count }
    }

    func increment() {
        lock.withLock { count += 1 }
    }
}
