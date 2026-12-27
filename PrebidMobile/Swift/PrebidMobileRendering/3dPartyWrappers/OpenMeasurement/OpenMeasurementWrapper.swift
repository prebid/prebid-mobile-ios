//
// Copyright 2018-2025 Prebid.org, Inc.

// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at

// http://www.apache.org/licenses/LICENSE-2.0

// Unless required by applicable law or agreed to in writing, software
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
//

import Foundation
import UIKit
import WebKit
import OMSDK_Prebidorg

/// Creates Open Measurement sessions. OMID types are never exposed publicly.
///
/// `internal`: the ObjC original was a private header, never public API. It conforms to the public `OMSessionWrapper`.
class OpenMeasurementWrapper: NSObject, OMSessionWrapper {

    // MARK: - Constants

    private static let partnerNameValue = "Prebidorg"
    private static let jsLibURLValue = "https://my.server.com/omsdk.js"
    private static let customRefIdValue = ""

    // MARK: - Properties

    static let shared = OpenMeasurementWrapper()

    /// Injectable so tests can make partner creation fail.
    let partnerName: String
    var jsLibURL: String { Self.jsLibURLValue }
    var customRefId: String { Self.customRefIdValue }

    /// Injectable so tests can make the activation fail.
    private let sdk: OMIDPrebidorgSDK

    var partner: OMIDPrebidorgPartner?

    var libraryManager: PrebidJSLibraryManager?

    // MARK: - Initialization

    override convenience init() {
        self.init(partnerName: Self.partnerNameValue)
    }

    init(partnerName: String = OpenMeasurementWrapper.partnerNameValue, sdk: OMIDPrebidorgSDK = .shared) {
        self.partnerName = partnerName
        self.sdk = sdk
        libraryManager = PrebidJSLibraryManager.shared
        super.init()
        initializeOMSDK()
    }

    // MARK: - OMSessionWrapper

    func injectJSLib(_ html: String, error: NSErrorPointer) -> String? {
        guard let jsLib = fetchOMSDKScript() else {
            let sessionError = PBMError.error(description: "The js lib for Open Measurement is not loaded.")
            if let error {
                error.pointee = sessionError
                Log.error("\(sessionError)")
            }
            return nil
        }

        do {
            return try OMIDPrebidorgScriptInjector.injectScriptContent(jsLib, intoHTML: html)
        } catch let injectionError as NSError {
            error?.pointee = injectionError
            return nil
        }
    }

    func initializeWebViewSession(_ webView: WKWebView, contentUrl: String?) -> OMSession? {

        let context: OMIDPrebidorgAdSessionContext
        do {
            guard let partner else {
                throw PBMError.error(description: "The Open Measurement partner is not created.")
            }
            context = try OMIDPrebidorgAdSessionContext(partner: partner,
                                                        webView: webView,
                                                        contentUrl: contentUrl,
                                                        customReferenceIdentifier: customRefId)
        } catch {
            Log.error("Unable to create Open Measurement session context with error: \(error.localizedDescription)")
            return nil
        }

        let configuration: OMIDPrebidorgAdSessionConfiguration
        do {
            configuration = try OMIDPrebidorgAdSessionConfiguration(creativeType: .htmlDisplay,
                                                                    impressionType: .onePixel,
                                                                    impressionOwner: .nativeOwner,
                                                                    mediaEventsOwner: .noneOwner,
                                                                    isolateVerificationScripts: false)
        } catch {
            Log.error("Unable to create Open Measurement session configuration with error: \(error.localizedDescription)")
            return nil
        }

        // The ObjC original logged an `NSError` that was never assigned; the session initializer logs the real cause.
        guard let session = OpenMeasurementSession(context: context, configuration: configuration) else {
            Log.error("Unable to create Open Measurement session")
            return nil
        }

        session.setupMainView(webView)

        return session
    }

    func initializeNativeVideoSession(
        _ videoView: UIView,
        verificationParameters: VideoVerificationParameters?
    ) -> OMSession? {
        // An ad without verification scripts is not measured: this is not an error.
        // An ad whose scripts were all rejected is not measured either, but its tag is broken.
        //
        // `NSURL(string:)` as in the ObjC original: it accepts strings `URL(string:)` rejects (S7.3-D).
        let resources = scriptResources(from: verificationParameters) { NSURL(string: $0) as URL? }
        
        if resources.isEmpty {
            if verificationParameters?.verificationResources.isEmpty ?? true {
                Log.debug("The video ad has no verification scripts, so no Open Measurement session is created.")
            } else {
                Log.warn("None of the video ad's verification scripts can be loaded, so no Open Measurement session is created.")
            }
            
            return nil
        }

        guard let jsLib = fetchOMSDKScript() else {
            Log.error("Open Measurement SDK can't work without valid js script")
            return nil
        }

        let context: OMIDPrebidorgAdSessionContext
        do {
            guard let partner else {
                throw PBMError.error(description: "The Open Measurement partner is not created.")
            }
            context = try OMIDPrebidorgAdSessionContext(partner: partner,
                                                        script: jsLib,
                                                        resources: resources,
                                                        contentUrl: nil,
                                                        customReferenceIdentifier: nil)
        } catch {
            Log.error("Unable to create Open Measurement session context with error: \(error.localizedDescription)")
            return nil
        }

        let configuration: OMIDPrebidorgAdSessionConfiguration
        do {
            configuration = try OMIDPrebidorgAdSessionConfiguration(creativeType: .video,
                                                                    impressionType: .onePixel,
                                                                    impressionOwner: .nativeOwner,
                                                                    mediaEventsOwner: .nativeOwner,
                                                                    isolateVerificationScripts: false)
        } catch {
            Log.error("Unable to create Open Measurement session configuration with error: \(error.localizedDescription)")
            return nil
        }

        guard let session = OpenMeasurementSession(context: context, configuration: configuration) else {
            Log.error("Unable to create Open Measurement session")
            return nil
        }

        session.setupMainView(videoView)

        return session
    }

    func initializeNativeDisplaySession(_ view: UIView,
                                        omidJSUrl: String,
                                        vendorKey: String?,
                                        parameters: String?) -> OMSession? {
        let resource = VideoVerificationResource()
        resource.url = omidJSUrl
        resource.vendorKey = vendorKey
        resource.params = parameters

        let verificationParameters = VideoVerificationParameters()
        verificationParameters.verificationResources = [resource]

        return initializeNativeDisplaySession(view, verificationParameters: verificationParameters)
    }

    /// Creates a session for an ad that the app draws with its own views. It runs every usable verification script.
    ///
    /// The impression type is viewable, so the impression must be reported once at least half of the view has been
    /// visible for one second. This is how OM SDK defines viewable for display ads.
    ///
    /// Not a requirement of `OMSessionWrapper`: that protocol is public, and a new requirement breaks its conformers.
    func initializeNativeDisplaySession(
        _ view: UIView,
        verificationParameters: VideoVerificationParameters
    ) -> OMSession? {
        guard sdk.isActive else {
            Log.error("Open Measurement SDK is not active, so no Open Measurement session is created.")
            return nil
        }

        let resources = scriptResources(from: verificationParameters, parseURL: Self.absoluteWebURL)

        guard !resources.isEmpty else {
            Log.warn("None of the native ad's verification scripts can be loaded, so no Open Measurement session is created.")
            return nil
        }

        guard let jsLib = fetchOMSDKScript() else {
            Log.error("Open Measurement SDK can't work without valid js script")
            return nil
        }

        let context: OMIDPrebidorgAdSessionContext
        do {
            guard let partner else {
                throw PBMError.error(description: "The Open Measurement partner is not created.")
            }
            context = try OMIDPrebidorgAdSessionContext(partner: partner,
                                                        script: jsLib,
                                                        resources: resources,
                                                        contentUrl: nil,
                                                        customReferenceIdentifier: nil)
        } catch {
            Log.error("Unable to create Open Measurement session context with error: \(error.localizedDescription)")
            return nil
        }

        let configuration: OMIDPrebidorgAdSessionConfiguration
        do {
            configuration = try OMIDPrebidorgAdSessionConfiguration(creativeType: .nativeDisplay,
                                                                    impressionType: .viewable,
                                                                    impressionOwner: .nativeOwner,
                                                                    mediaEventsOwner: .noneOwner,
                                                                    isolateVerificationScripts: false)
        } catch {
            Log.error("Unable to create Open Measurement session configuration with error: \(error.localizedDescription)")
            return nil
        }

        guard let session = OpenMeasurementSession(context: context, configuration: configuration) else {
            Log.error("Unable to create Open Measurement session")
            return nil
        }

        session.setupMainView(view)

        return session
    }

    // MARK: - Internal

    private func initializeOMSDK() {
        // The ObjC original logged an `NSError` that was never assigned; `activate()` reports nothing else.
        if !sdk.activate() {
            Log.error("Prebid SDK can't initialize Open Measurement SDK")
        }

        partner = OMIDPrebidorgPartner(name: partnerName, versionString: Functions.sdkVersion)
    }

    func fetchOMSDKScript() -> String? {
        libraryManager?.getOMSDKLibrary()
    }

    /// The verification scripts that OM SDK can run. A script that is rejected doesn't affect the others.
    private func scriptResources(
        from verificationParameters: VideoVerificationParameters?,
        parseURL: (String) -> URL?
    ) -> [OMIDPrebidorgVerificationScriptResource] {
        var scripts = [OMIDPrebidorgVerificationScriptResource]()

        // The messages leave the verification parameters out: they may hold tokens of the bid.
        for vastResource in verificationParameters?.verificationResources ?? [] {
            let vendor = vastResource.vendorKey ?? "(null)"

            guard let urlString = vastResource.url else {
                Log.error("Invalid Verification Resource. The url should be provided. vendorKey: \(vendor)")
                continue
            }

            let loggedURL = Self.urlWithoutTokens(urlString)

            guard let url = parseURL(urlString) else {
                Log.error("The URL for OM Verification Resource is invalid. Url: \(loggedURL), vendorKey: \(vendor)")
                continue
            }

            // VerificationParameters is optional in VAST, but OM SDK rejects an empty vendor or parameters.
            let resource: OMIDPrebidorgVerificationScriptResource?
            if let vendorKey = vastResource.vendorKey, !vendorKey.isEmpty, let params = vastResource.params, !params.isEmpty {
                resource = OMIDPrebidorgVerificationScriptResource(url: url, vendorKey: vendorKey, parameters: params)
            } else {
                if let params = vastResource.params, !params.isEmpty {
                    Log.warn("OM verification parameters are not passed because the Verification has no vendor. Url: \(loggedURL)")
                }

                resource = OMIDPrebidorgVerificationScriptResource(url: url)
            }

            guard let resource else {
                Log.error("Can't create OM Verification Resource. Url: \(loggedURL), vendorKey: \(vendor)")
                continue
            }

            scripts.append(resource)
        }

        return scripts
    }

    /// The URL of a native ad's script, which has to be an http(s) one with a host and valid as it was sent.
    /// `NSURL(string:)` accepts more: relative paths, other schemes, and from iOS 17 on also characters that it escapes.
    private static func absoluteWebURL(_ string: String) -> URL? {
        guard let url = URL.urlWithoutEncoding(from: string),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = url.host, !host.isEmpty else {
            return nil
        }

        return url
    }

    /// The URL for a log message, without the user info, the query and the fragment.
    private static func urlWithoutTokens(_ string: String) -> String {
        string
            .prefix { $0 != "?" && $0 != "#" }
            .replacingOccurrences(of: "//[^/]*@", with: "//", options: .regularExpression)
    }
}
