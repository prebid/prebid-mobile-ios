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

private class MockUserAgentPersistence: UserAgentPersistence {
    var userAgent: String?
    required init(osVersion: String? = nil) {}
}

class UserAgentServiceTest: XCTestCase {
    
    var expectationUserAgentExecuted: XCTestExpectation?
    
    var service: UserAgentService {
        UserAgentService(store: MockUserAgentPersistence())
    }
    
    func testUserAgentService() {
        expectationUserAgentExecuted = expectation(description: "expectationUserAgentExecuted")
        
        let userAgentService = service
        
        userAgentService.fetchUserAgent { [weak self] userAgentString in
            XCTAssert(userAgentService.userAgent == userAgentString)
            
            XCTAssert(userAgentString.PBMdoesMatch("^Mozilla"))
            
            if UIDevice.current.userInterfaceIdiom == .pad {
                XCTAssert(userAgentString.PBMdoesMatch("iPad"))
            } else if UIDevice.current.userInterfaceIdiom == .phone {
                XCTAssert(userAgentString.PBMdoesMatch("iPhone"))
            }
            
            XCTAssert(userAgentString.PBMdoesMatch("AppleWebKit"))
            
            self?.expectationUserAgentExecuted?.fulfill()
        }
        
        waitForExpectations(timeout: 15)
    }
    
    func testSharedCreation() {
        let uaServiceShared = UserAgentService.shared
        XCTAssertNotNil(uaServiceShared)
        XCTAssert(uaServiceShared === UserAgentService.shared)
    }
    
    func testFromBackgroundThread() {
        let expectationCheckThread = self.expectation(description: "Check thread expectation")
        
        DispatchQueue.global(qos: .utility).async {
            print(self.service.userAgent)
            expectationCheckThread.fulfill()
        }
        
        waitForExpectations(timeout: 1)
    }
    
    func testMultipleCalls() {
        let userAgentService = service

        expectationUserAgentExecuted = expectation(description: "expectationUserAgentExecuted")
        expectationUserAgentExecuted?.expectedFulfillmentCount = 3
        
        userAgentService.fetchUserAgent { [weak self] _ in
            self?.expectationUserAgentExecuted?.fulfill()
        }
        
        userAgentService.fetchUserAgent { [weak self] _ in
            self?.expectationUserAgentExecuted?.fulfill()
        }
        
        userAgentService.fetchUserAgent { [weak self] _  in
            self?.expectationUserAgentExecuted?.fulfill()
        }
        
        waitForExpectations(timeout: 10)
        
        XCTAssert(userAgentService.userAgent.isEmpty == false)
    }
    
    func testPersistence() {
        let userAgentService = UserAgentService()

        expectationUserAgentExecuted = expectation(description: "expectationUserAgentExecuted")
        expectationUserAgentExecuted?.expectedFulfillmentCount = 2
        
        userAgentService.fetchUserAgent { [weak self] _ in
            self?.expectationUserAgentExecuted?.fulfill()
        }
        
        userAgentService.fetchUserAgent { [weak self] _ in
            self?.expectationUserAgentExecuted?.fulfill()
        }
        
        waitForExpectations(timeout: 10)
        
        XCTAssert(userAgentService.userAgent.isEmpty == false)
    }
}

// These tests exercise startup and concurrent requests without launching WebKit.
final class UserAgentStartupTests: XCTestCase {
    func testCachedLookupCompletesInlineWithoutWebKit() {
        let store = MockUserAgentPersistence()
        store.userAgent = "cached"
        let service = UserAgentService(store: store) { _ in XCTFail("Unexpected lookup") }
        service.prewarmAfterFirstFrame()
        var value: String?
        service.fetchUserAgent { value = $0 }
        XCTAssertEqual(value, "cached")
    }

    func testImmediateRequestsShareOneLookupAndCancelScheduledPrewarm() {
        let store = MockUserAgentPersistence()
        var lookups = 0
        var finish: ((String?) -> Void)?
        let service = UserAgentService(store: store) { completion in
            XCTAssertTrue(Thread.isMainThread)
            lookups += 1
            finish = completion
        }
        let checked = expectation(description: "All callers completed")
        var results: [String] = []
        service.prewarmAfterFirstFrame()
        service.prewarmAfterFirstFrame()
        DispatchQueue.main.async {
            // The initialization queue has drained but no display refresh has run.
            XCTAssertEqual(lookups, 0)
        }
        for _ in 0..<3 {
            service.fetchUserAgent { results.append($0) }
        }
        DispatchQueue.main.async {
            XCTAssertEqual(lookups, 1)
            XCTAssertTrue(results.isEmpty)
            finish?("agent")
            finish = nil
            XCTAssertEqual(results, ["agent", "agent", "agent"])
            XCTAssertEqual(store.userAgent, "agent")
            XCTAssertEqual(service.userAgent, "agent")
            checked.fulfill()
        }
        wait(for: [checked], timeout: 2)
    }

    func testFailureReleasesWaitersAndAllowsRetryFromCallback() {
        let store = MockUserAgentPersistence()
        var lookups = 0
        let service = UserAgentService(store: store) { completion in
            lookups += 1
            let value = lookups == 1 ? nil : "retry"
            DispatchQueue.main.async { completion(value) }
        }
        let done = expectation(description: "Both failures and retry")
        done.expectedFulfillmentCount = 3
        service.fetchUserAgent { value in
            XCTAssertEqual(value, "")
            XCTAssertNil(store.userAgent)
            done.fulfill()
            service.fetchUserAgent { retry in
                XCTAssertEqual(retry, "retry")
                done.fulfill()
            }
        }
        service.fetchUserAgent { value in
            XCTAssertEqual(value, "")
            done.fulfill()
        }
        wait(for: [done], timeout: 2)
        XCTAssertEqual(lookups, 2)
        XCTAssertEqual(store.userAgent, "retry")
    }

    func testQueuedCallRechecksCacheAfterLookupFinishes() {
        var lookups = 0
        let service = UserAgentService(store: MockUserAgentPersistence()) { completion in
            lookups += 1
            completion("agent")
        }
        let done = expectation(description: "Both requests completed")
        done.expectedFulfillmentCount = 2
        for _ in 0..<2 {
            service.fetchUserAgent { value in
                XCTAssertEqual(value, "agent")
                done.fulfill()
            }
        }
        wait(for: [done], timeout: 2)
        XCTAssertEqual(lookups, 1)
    }
}
