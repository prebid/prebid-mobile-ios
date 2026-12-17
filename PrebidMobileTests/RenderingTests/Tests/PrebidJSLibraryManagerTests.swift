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
    
    override func setUp() {
        super.setUp()
        PrebidJSLibraryManager.shared.downloadLibraries()
    }
    
    override func tearDown() {
        super.tearDown()
        PrebidJSLibraryManager.shared.clearData()
    }
    
    func testMRAIDLibrary() {
        let library = PrebidJSLibraryManager.shared.mraidLibrary
        XCTAssertTrue(library.name == "mraid")
        XCTAssert(library.downloadURLString?.contains("mraid.js") == true)
    }
    
    func testOMSDKLibrary() {
        let library = PrebidJSLibraryManager.shared.omsdkLibrary
        XCTAssertEqual(library.name, "omsdk-\(Prebid.shared.omsdkVersion)")
        XCTAssert(library.downloadURLString?.contains("omsdk.js") == true)
    }
    
    func testRemoveOutdatedOMSDKLibrariesKeepsCurrentScriptAndOtherLibraries() {
        let manager = PrebidJSLibraryManager()
        let currentName = manager.omsdkLibrary.name
        manager.saveLibrary(with: "omsdk", contents: "legacy")
        manager.saveLibrary(with: "omsdk-1.5.5", contents: "outdated")
        manager.saveLibrary(with: currentName, contents: "current")
        manager.saveLibrary(with: "mraid", contents: "mraid")
        
        manager.removeOutdatedOMSDKLibraries()
        
        XCTAssertNil(manager.getLibraryFromDisk(with: "omsdk"))
        XCTAssertNil(manager.getLibraryFromDisk(with: "omsdk-1.5.5"))
        XCTAssertEqual(manager.getLibraryFromDisk(with: currentName), "current")
        XCTAssertEqual(manager.getLibraryFromDisk(with: "mraid"), "mraid")
    }
    
    func testDownloadLibrariesRemovesScriptCachedForAnotherOMSDKVersion() {
        let manager = PrebidJSLibraryManager()
        manager.saveLibrary(with: "mraid", contents: "mraid")
        manager.saveLibrary(with: "omsdk", contents: "legacy")
        
        manager.downloadLibraries()
        
        XCTAssertNil(manager.getLibraryFromDisk(with: "omsdk"))
        XCTAssertEqual(manager.getLibraryFromDisk(with: "mraid"), "mraid")
    }
    
    func testDownloadLibrariesKeepsScriptCachedForCurrentOMSDKVersion() {
        let manager = PrebidJSLibraryManager()
        let currentName = manager.omsdkLibrary.name
        manager.saveLibrary(with: "mraid", contents: "mraid")
        manager.saveLibrary(with: currentName, contents: "current")
        
        manager.downloadLibraries()
        
        XCTAssertEqual(manager.getLibraryFromDisk(with: currentName), "current")
    }
    
    func testSaveLibrary_FetchCached() {
        let libraryName = "test"
        let contentsString = "test_content"
        
        let manager = PrebidJSLibraryManager()
        manager.saveLibrary(with: libraryName, contents: contentsString)
        
        let cachedLibraryContents = manager.getLibraryFromDisk(with: libraryName)
        XCTAssert(cachedLibraryContents == contentsString)
    }
    
    func testGetMRAIDLibrary() {
        let manager = PrebidJSLibraryManager()
        XCTAssertNotNil(manager.getMRAIDLibrary)
    }
    
    func testGetOMSDKLibrary() {
        let manager = PrebidJSLibraryManager()
        XCTAssertNotNil(manager.getOMSDKLibrary)
    }
}
