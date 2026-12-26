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

import UIKit
@testable import PrebidMobile

class MockUIApplication: NSObject, PBMUIApplicationProtocol {

    /// `.zero` stands for a hidden status bar, as `UIStatusBarManager.statusBarFrame` reports it.
    var pbmStatusBarFrame = CGRect(x: 0.0, y: 0.0, width: 1.0, height:2.0)
    var pbmInterfaceOrientation = UIInterfaceOrientation.portrait
    var pbmKeyWindow: UIWindow?

    var openURLClosure:((URL)->Bool)?
    
    func openURL(url: URL) -> Bool {
        return self.openURLClosure?(url) ?? false
    }
    
    func open(_ url: URL,
              options: [UIApplication.OpenExternalURLOptionsKey: Any],
              completionHandler completion: (@MainActor @Sendable (Bool) -> Void)? = nil) {
        let result = openURL(url: url)
        if let completion {
            DispatchQueue.main.async {
                completion(result)
            }
        }
    }
}

/// `UIWindow.safeAreaInsets` is read-only and reflects the real device, so a window whose
/// insets are dictated by the test is the only way to assert what `Functions.safeAreaInsets`
/// read from the application it resolved.
class MockKeyWindow: UIWindow {

    var mockSafeAreaInsets: UIEdgeInsets = .zero

    override var safeAreaInsets: UIEdgeInsets { mockSafeAreaInsets }
}
