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

import WebKit

@objc(PBMUserAgentService) @objcMembers
public class UserAgentService: NSObject {
    
    public static let shared: UserAgentService = {
        let service = UserAgentService()
        service.prewarmAfterFirstFrame()
        return service
    }()

    // A cache hit completes synchronously on the caller's thread. WebKit and the
    // list of waiting callers stay on the main queue, including on a cache miss.
    private let lock = NSLock()
    private var cachedUserAgent: String
    public var userAgent: String {
        lock.withLock { cachedUserAgent }
    }

    private var store: UserAgentPersistence
    private let readUserAgent: (@escaping (String?) -> Void) -> Void
    // nil means idle. A prewarm in progress has an empty list until the first bid.
    private var waiting: [(String) -> Void]?
    private var displayLink: CADisplayLink?
    private var sawFirstTick = false

    required init(
        store: UserAgentPersistence = UserAgentDefaults(),
        readUserAgent: @escaping (@escaping (String?) -> Void) -> Void = UserAgentService.readFromWebKit
    ) {
        self.store = store
        self.cachedUserAgent = store.userAgent ?? ""
        self.readUserAgent = readUserAgent
        super.init()
    }

    func prewarmAfterFirstFrame() {
        guard userAgent.isEmpty else { return }
        DispatchQueue.main.async {
            guard self.userAgent.isEmpty, self.waiting == nil, self.displayLink == nil else { return }
            let link = CADisplayLink(target: self, selector: #selector(self.displayTick))
            self.displayLink = link
            self.sawFirstTick = false
            link.add(to: .main, forMode: .default)
        }
    }

    // A display link fires before drawing. Give the app a refresh interval to
    // present its first frame before starting WebKit. A bid can start it sooner.
    @objc private func displayTick() {
        guard sawFirstTick else {
            sawFirstTick = true
            return
        }
        startOrJoinLookup(completion: nil)
    }

    func fetchUserAgent(completion: @escaping (String) -> Void) {
        let cached = userAgent
        guard cached.isEmpty else {
            completion(cached)
            return
        }

        DispatchQueue.main.async {
            self.startOrJoinLookup(completion: completion)
        }
    }

    private func startOrJoinLookup(completion: ((String) -> Void)?) {
        displayLink?.invalidate()
        displayLink = nil

        // Another lookup may have completed while this call was queued.
        let cached = userAgent
        guard cached.isEmpty else {
            completion?(cached)
            return
        }

        if waiting != nil {
            if let completion { waiting?.append(completion) }
            return
        }
        waiting = completion.map { [$0] } ?? []

        readUserAgent { result in
            if let result, !result.isEmpty {
                self.lock.withLock { self.cachedUserAgent = result }
                self.store.userAgent = result
            }

            // Clear the list before calling out so a failed lookup can be retried.
            let callbacks = self.waiting ?? []
            self.waiting = nil
            let value = self.userAgent
            callbacks.forEach { $0(value) }
        }
    }

    private static func readFromWebKit(completion: @escaping (String?) -> Void) {
        let webView = WKWebView()
        webView.evaluateJavaScript("navigator.userAgent") { result, error in
            if let error { Log.error(error.localizedDescription) }
            withExtendedLifetime(webView) {
                completion(result as? String)
            }
        }
    }
}
