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

import Foundation
import TestUtils

@testable import PrebidMobile

/// Records what OM SDK sends to its JavaScript service, so tests see the events of a real session.
///
/// OM SDK runs the service script of a native session in a JavaScript context and calls the script's `omidBridge`.
/// The recorder provides a script whose bridge reports each call with a request, the only way out of that context.
/// `PBHTTPStubbingManager` broadcasts the requests of all URL sessions and doesn't let them reach the network.
final class OMCommandRecorder {

    struct Command {
        let name: String
        let arguments: [Any]
    }

    /// Creates sessions that report to this recorder.
    let wrapper = OpenMeasurementWrapper()

    private let host = "\(UUID().uuidString.lowercased()).om-recorder.invalid"
    private let broadcastedRequests: Bool
    private var observer: NSObjectProtocol?

    private let lock = NSLock()
    private var commandsBySession = [Int : [Int : Command]]()

    init() {
        let stubbingManager = PBHTTPStubbingManager.shared()!
        broadcastedRequests = stubbingManager.broadcastRequests
        stubbingManager.broadcastRequests = true

        wrapper.libraryManager = LibraryManager(host: host)

        observer = NotificationCenter.default.addObserver(
            forName: .pbhttpStubURLProtocolRequestDidLoad,
            object: nil,
            queue: nil
        ) { [weak self] notification in
            self?.record((notification.userInfo?[kPBHTTPStubURLProtocolRequest] as? URLRequest)?.url)
        }
    }

    /// Call it when the test ends. `deinit` is too late: a request that is being recorded on another thread keeps the
    /// recorder for longer, and restoring the setting then would stop the recorder of the next test.
    func stop() {
        observer.map(NotificationCenter.default.removeObserver)
        observer = nil
        PBHTTPStubbingManager.shared().broadcastRequests = broadcastedRequests
    }

    /// The commands of every session in the order they were sent. The sessions are in the order they were created.
    var sessions: [[Command]] {
        lock.lock()
        defer { lock.unlock() }

        return commandsBySession.sorted { $0.key < $1.key }.map { _, commands in
            commands.sorted { $0.key < $1.key }.map(\.value)
        }
    }

    /// What the verification scripts learn about the ad itself, for every session: the commands without the reports
    /// about the position of the view and the state of the app, which come at any time.
    var events: [[String]] {
        let names = ["startSession", "publishLoadedEvent", "publishImpressionEvent", "finishSession"]
        return sessions.map { $0.map(\.name).filter(names.contains) }
    }

    /// The same request may be broadcast more than once.
    private func record(_ url: URL?) {
        guard let url, url.host == host,
              let json = url.query?.removingPercentEncoding,
              let command = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String : Any],
              let session = command["session"] as? Int,
              let index = command["index"] as? Int,
              let name = command["name"] as? String else {
            return
        }

        lock.lock()
        defer { lock.unlock() }

        commandsBySession[session, default: [:]][index] = Command(
            name: name,
            arguments: command["arguments"] as? [Any] ?? []
        )
    }
}

/// Provides the service script. OM SDK gets it once per session and runs it in a context of that session.
///
/// The sessions and their commands are numbered, because the requests may arrive in another order.
private final class LibraryManager: PrebidJSLibraryManager {

    private let host: String
    private var sessionCount = 0

    init(host: String) {
        self.host = host
        super.init()
    }

    override func getOMSDKLibrary() -> String? {
        sessionCount += 1

        return """
        let count = 0;
        this.omidBridge = new Proxy({}, {
            get: (target, name) => (...args) => {
                const command = JSON.stringify({ session: \(sessionCount), index: count++, name: name, arguments: args });
                omidNative.sendUrl("https://\(host)/?" + encodeURIComponent(command), () => {}, () => {});
            }
        });
        """
    }
}
