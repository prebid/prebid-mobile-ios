/*   Copyright 2018-2021 Prebid.org, Inc.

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

import UIKit

protocol PBMUIApplicationProtocol: NSObjectProtocol {

    /// The orientation of the app's interface.
    ///
    /// Read from the window scene: `UIApplication.statusBarOrientation`, deprecated since
    /// iOS 13, returns `.unknown` on iOS 27, which every `isPortrait` check read as landscape.
    var pbmInterfaceOrientation: UIInterfaceOrientation { get }

    /// The frame of the status bar in the app's window scene, `.zero` when the status bar is hidden.
    ///
    /// Read from the scene's `statusBarManager`: `UIApplication.statusBarFrame`, deprecated
    /// since iOS 13, returns `CGRect.null` on iOS 27 whether the status bar is shown or not.
    var pbmStatusBarFrame: CGRect { get }

    /// The window the SDK measures safe-area insets against.
    ///
    /// Part of the protocol so that `Functions.safeAreaInsets` can resolve it through the
    /// `Functions.application` test-injection seam like every other application read.
    /// Deliberately not named `keyWindow`: that would bind the `UIApplication` conformance
    /// to the property deprecated since iOS 13, whose result is undefined for multi-scene
    /// apps — the case that matters for an SDK rendering inside a host app's window.
    var pbmKeyWindow: UIWindow? { get }

    func open(_ url: URL,
              options: [UIApplication.OpenExternalURLOptionsKey: Any],
              completionHandler: (@MainActor @Sendable (Bool) -> Void)?)
}

extension UIApplication: PBMUIApplicationProtocol {

    var pbmKeyWindow: UIWindow? {
        connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .last { $0.isKeyWindow }
    }

    var pbmInterfaceOrientation: UIInterfaceOrientation {
        pbmWindowScene?.pbmInterfaceOrientation ?? .unknown
    }

    var pbmStatusBarFrame: CGRect {
        pbmWindowScene?.statusBarManager?.statusBarFrame ?? .zero
    }

    /// The scene app-wide values are read from: the key window's, else an application scene,
    /// preferring an active one. An external display's scene is never chosen. With no key
    /// window and several active application scenes, which one is used is unspecified.
    private var pbmWindowScene: UIWindowScene? {
        if let scene = pbmKeyWindow?.windowScene {
            return scene
        }

        let scenes = connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.session.role == .windowApplication }

        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    }
}

extension UIWindowScene {

    /// The scene's interface orientation.
    ///
    /// `effectiveGeometry.interfaceOrientation` exists from iOS 16; `interfaceOrientation`,
    /// deprecated in iOS 26, is only read on iOS 15.
    var pbmInterfaceOrientation: UIInterfaceOrientation {
        if #available(iOS 16.0, *) {
            return effectiveGeometry.interfaceOrientation
        }

        return interfaceOrientation
    }
}
