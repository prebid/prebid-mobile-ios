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

import Foundation
import OMSDK_Prebidorg

fileprivate let PBMJSLibraryFileDirectory = "PBMJSLibraries"

fileprivate let mraidLibraryURL = "https://cdn.jsdelivr.net/gh/prebid/prebid-mobile-ios@master/js/mraid.js"

typealias PrebidJSLibraryContentsCallback = (String?) -> ()

class PrebidJSLibraryManager: NSObject {
    
    static let shared = PrebidJSLibraryManager()
    
    var mraidLibrary: PrebidJSLibrary = {
        PrebidJSLibrary(name: "mraid", downloadURLString: mraidLibraryURL)
    }()
    
    private static let bundledOMSDKScript: String? = {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle(for: PrebidJSLibraryManager.self)
        #endif
        guard let url = bundle.url(forResource: "omsdk", withExtension: "js") else {
            return nil
        }
        return try? String(contentsOf: url, encoding: .utf8)
    }()

    private let connection: PrebidServerConnection
    private let serviceScript: String?

    init(connection: PrebidServerConnection = .shared,
         bundledOMSDKScript: String? = PrebidJSLibraryManager.bundledOMSDKScript) {
        self.connection = connection
        // The IAB script reports versions such as '1.6.14-iab699'. Keep it paired with the native SDK.
        let versionMarker = "'\(Self.omsdkReleaseVersion(from: OMIDPrebidorgSDK.versionString()))-iab"
        serviceScript = bundledOMSDKScript.flatMap { $0.contains(versionMarker) ? $0 : nil }
        super.init()
    }

    /// The native OM SDK reports its version with the partner namespace, such as `1.6.14-Prebidorg`.
    static func omsdkReleaseVersion(from nativeVersionString: String) -> String {
        nativeVersionString.components(separatedBy: "-").first ?? nativeVersionString
    }

    func prepareLibraries() {
        if serviceScript != nil {
            removeCachedOMSDKLibraries()
        } else {
            Log.error("Could not load the bundled OM SDK service script for the native SDK version")
        }
        _ = getMRAIDLibrary()
    }

    func getMRAIDLibrary() -> String? {
        if let contents = getLibraryFromDisk(with: mraidLibrary.name) {
            return contents
        }
        downloadJSLibrary(
            libraryName: mraidLibrary.name,
            downloadURLString: mraidLibrary.downloadURLString,
            with: connection
        )
        return nil
    }

    func getOMSDKLibrary() -> String? {
        serviceScript
    }
    
    func downloadJSLibrary(
        libraryName: String,
        downloadURLString: String?,
        with connection: PrebidServerConnectionProtocol,
        completion: PrebidJSLibraryContentsCallback? = nil
    ) {
        guard let urlString = downloadURLString, !urlString.isEmpty else {
            completion?(nil)
            Log.error("Could not load remote library - download URL is empty")
            return
        }
        
        // Not `.background`: HTML creatives can't render until mraid.js is cached, and the OS
        // defers `.background` work and network tasks by tens of seconds under load.
        DispatchQueue.global(qos: .utility).async {
            connection.download(urlString) { [weak self] response in
                guard let data = response.rawData, response.error == nil else {
                    completion?(nil)
                    Log.error("Error occured during fetching remote library")
                    return
                }
                
                // updating contents string
                let contentsString = String(data: data, encoding: .utf8)
                
                DispatchQueue.main.async {
                    completion?(contentsString)
                }
                
                // saving library into disk memory
                self?.saveLibrary(with: libraryName, contents: contentsString)
            }
        }
    }
    
    func saveLibrary(with name: String, contents: String?) {
        guard let libContentsURL = getPath(with: "\(name).js") else {
            return
        }
        
        guard let data = contents?.data(using: .utf8) else {
            return
        }
        
        do {
            try data.write(to: libContentsURL)
        } catch {
            Log.error("Error occurred while saving js lib: \(error.localizedDescription)")
        }
    }
    
    func getLibraryFromDisk(with name: String) -> String? {
        guard let path = getPath(with: "\(name).js") else {
            return nil
        }
        
        do {
            let data = try Data(contentsOf: path)
            return String(data: data, encoding: .utf8)
        } catch {
            Log.info("Error occured while reading library from disk: \(error.localizedDescription)")
        }
        
        return nil
    }
    
    /// The bundled script replaces both the old unversioned and versioned downloads.
    private func removeCachedOMSDKLibraries() {
        let fileManager = FileManager.default
        guard let directoryURL = getPath(),
              let files = try? fileManager.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: [.isRegularFileKey]) else {
            return
        }

        for file in files {
            let fileName = file.lastPathComponent
            guard file.pathExtension == "js",
                  fileName == "omsdk.js" || fileName.hasPrefix("omsdk-"),
                  (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else {
                continue
            }

            do {
                try fileManager.removeItem(at: file)
            } catch {
                Log.warn("Could not remove the cached OM SDK script \(fileName): \(error.localizedDescription)")
            }
        }
    }
    
    /**
     For debug use only!
     */
    func clearData() {
        let fileManager = FileManager.default
        
        guard let cacheDirectory = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            Log.error("Cache directory does not exist")
            return
        }
        
        let directoryURL = cacheDirectory.appendingPathComponent(PBMJSLibraryFileDirectory)
        
        do {
            let directoryContents = try FileManager.default.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: nil, options: [])
            for file in directoryContents {
                do {
                    try fileManager.removeItem(at: file)
                }
                catch let error as NSError {
                    Log.error("Ooops! Something went wrong: \(error)")
                }
            }
        } catch {
            Log.error(error.localizedDescription)
        }
    }
    
    func getPath() -> URL? {
        guard let cacheDirectory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            Log.error("Cache directory does not exist")
            return nil
        }
        
        let directoryURL = cacheDirectory.appendingPathComponent(PBMJSLibraryFileDirectory)
        
        if !FileManager.default.fileExists(atPath: directoryURL.path) {
            do {
                try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true, attributes: nil)
            } catch {
                Log.error("Error creating directory: \(error.localizedDescription)")
                return nil
            }
        }
        
        return directoryURL
    }
    
    func getPath(with fileName: String) -> URL? {
        guard let path = getPath() else { return nil }
        return path.appendingPathComponent(fileName)
    }
}
