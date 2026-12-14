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

import UIKit
import PrebidMobile

/// Loads a banner while `SampleExtendedIdProvider` is registered, and lists the EID sources the SDK
/// adds to the bid request.
final class ExtendedIdProviderBannerController: PrebidBannerController {

    private let sampleIdProvider = SampleExtendedIdProvider()
    private let eidSourcesLabel = UILabel()

    required init(rootController: AdapterViewController) {
        super.init(rootController: rootController)

        Prebid.register(sampleIdProvider, as: .extendedIds)

        eidSourcesLabel.accessibilityIdentifier = "eidSourcesLabel"
        rootController.actionsView.addArrangedSubview(eidSourcesLabel)
    }

    deinit {
        Prebid.unregister(sampleIdProvider, as: .extendedIds)
    }

    override func loadAd() {
        let sources = Targeting.shared.getExtendedIds().map(\.source)
        eidSourcesLabel.text = "EID sources: \(sources.joined(separator: ", "))"

        super.loadAd()
    }
}
