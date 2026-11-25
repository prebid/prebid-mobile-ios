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

class VastWrapperAd: VastAbstractAd {

    /// The location of the next VAST tag.
    var vastURI: String?

    var vastResponse: VastResponse?

    var depth = 0
    var followAdditionalWrappers = true
    var allowMultipleAds = false
    var fallbackOnNoAd = false
    /// The stand-alone InLine ad that takes this Wrapper's place when it leads to no ads (`fallbackOnNoAd`),
    /// in a response limited to one ad. Set by the ads builder.
    var fallbackAd: VastAbstractAd?

    /// The verifications of the wrapper. They are merged into the InLine ads it resolves to.
    var verificationParameters = VideoVerificationParameters()

    override init() {
        super.init()
    }
}
