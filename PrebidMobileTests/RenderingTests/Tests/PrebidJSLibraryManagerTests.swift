/*   Copyright 2018-2023 Prebid.org, Inc.
 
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

class PrebidJSLibraryManagerTests: XCTestCase {
    func testMRAIDLibrary() {
        let library = PrebidJSLibraryManager().mraidLibrary
        XCTAssertEqual(library.name, "mraid")
        XCTAssertTrue(library.downloadURLString?.contains("mraid.js") == true)
    }

    func testPrepareLibrariesUsesBundledOMSDKAndRemovesCachedCopies() throws {
        let manager = try makeManager()
        let version = Prebid.shared.omsdkVersion
        let currentCacheName = "omsdk-\(version)"
        manager.saveLibrary(with: "omsdk", contents: "legacy")
        manager.saveLibrary(with: "omsdk-1.5.5", contents: "outdated")
        manager.saveLibrary(with: currentCacheName, contents: "stale CDN response")
        manager.saveLibrary(with: "mraid", contents: "mraid")

        let script = try XCTUnwrap(manager.getOMSDKLibrary())
        let releaseVersion = PrebidJSLibraryManager.omsdkReleaseVersion(from: version)
        XCTAssertTrue(script.contains("'\(releaseVersion)-iab"))

        manager.prepareLibraries()

        XCTAssertEqual(manager.getOMSDKLibrary(), script)
        XCTAssertNil(manager.getLibraryFromDisk(with: "omsdk"))
        XCTAssertNil(manager.getLibraryFromDisk(with: "omsdk-1.5.5"))
        XCTAssertNil(manager.getLibraryFromDisk(with: currentCacheName))
        XCTAssertEqual(manager.getMRAIDLibrary(), "mraid")
    }

    /// The native SDK adds the partner namespace to its version, and the service script does not.
    func testOMSDKReleaseVersionDropsPartnerNamespace() {
        XCTAssertEqual(PrebidJSLibraryManager.omsdkReleaseVersion(from: "1.6.14-Prebidorg"), "1.6.14")
        XCTAssertEqual(PrebidJSLibraryManager.omsdkReleaseVersion(from: "1.6.14"), "1.6.14")
        XCTAssertEqual(PrebidJSLibraryManager.omsdkReleaseVersion(from: Prebid.shared.omsdkVersion) + "-Prebidorg",
                       Prebid.shared.omsdkVersion)
    }

    func testPrepareLibrariesPreservesCachedOMSDKWhenBundledScriptIsMissing() throws {
        let manager = try makeManager(CacheTestLibraryManager(bundledOMSDKScript: nil))
        manager.saveLibrary(with: "omsdk", contents: "legacy")
        manager.saveLibrary(with: "mraid", contents: "mraid")

        manager.prepareLibraries()

        XCTAssertNil(manager.getOMSDKLibrary())
        XCTAssertEqual(manager.getLibraryFromDisk(with: "omsdk"), "legacy")
    }

    func testPrepareLibrariesPreservesCachedOMSDKWhenBundledVersionDoesNotMatch() throws {
        let manager = try makeManager(CacheTestLibraryManager(bundledOMSDKScript: "var version = '1.4.1-iab3682';"))
        manager.saveLibrary(with: "omsdk-1.5.5", contents: "outdated")
        manager.saveLibrary(with: "mraid", contents: "mraid")

        manager.prepareLibraries()

        XCTAssertNil(manager.getOMSDKLibrary())
        XCTAssertEqual(manager.getLibraryFromDisk(with: "omsdk-1.5.5"), "outdated")
    }

    func testSaveLibrary_FetchCached() throws {
        let manager = try makeManager()
        manager.saveLibrary(with: "mraid", contents: "cached mraid")
        XCTAssertEqual(manager.getMRAIDLibrary(), "cached mraid")
    }

    private func makeManager(_ manager: CacheTestLibraryManager = CacheTestLibraryManager()) throws -> CacheTestLibraryManager {
        let fileManager = FileManager.default
        let directory = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try fileManager.removeItem(at: directory) }
        manager.cacheDirectory = directory
        return manager
    }
}

private final class CacheTestLibraryManager: PrebidJSLibraryManager {
    var cacheDirectory: URL?

    override func getPath() -> URL? {
        cacheDirectory
    }
}
