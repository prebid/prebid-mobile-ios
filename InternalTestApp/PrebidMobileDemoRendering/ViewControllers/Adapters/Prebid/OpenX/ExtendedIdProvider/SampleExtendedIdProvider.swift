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
import PrebidMobile

/// An extended ID provider that makes up one device ID when it is registered.
final class SampleExtendedIdProvider: NSObject, ExtendedIdProvider {

    static let source = "sample-id-provider.example"

    let providerInfo = ExtendedIdProviderInfo(name: SampleExtendedIdProvider.source, version: "1.0.0")

    // `getExtendedIds()` may be called on any thread, so the ID is behind a lock.
    private let lock = NSLock()
    private var userId: String?

    func onRegister() {
        lock.lock()
        defer { lock.unlock() }
        userId = UUID().uuidString
    }

    func getExtendedIds() -> [ExtendedId] {
        lock.lock()
        defer { lock.unlock() }
        guard let userId else {
            return []
        }
        // Agent type 1: the ID belongs to this device
        return [ExternalUserId(source: Self.source, uids: [UserUniqueID(uniqueId: userId, aType: 1)])]
    }
}
