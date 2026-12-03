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

import Foundation

protocol AdLoadFlowControllerDelegate: NSObjectProtocol {

    // Loading callbacks
    func adLoadFlowController(_ adLoadFlowController: AdLoadFlowController,
                                    failedWithError error: Error?)

    // Refresh controls hooks
    func adLoadFlowControllerWillSendBidRequest(_ adLoadFlowController: AdLoadFlowController)
    func adLoadFlowControllerWillRequestPrimaryAd(_ adLoadFlowController: AdLoadFlowController)

    // Hook to refuse an auto-refresh tick. A load that has already started is never gated:
    // it runs to completion so the app always gets a callback for it.
    func adLoadFlowControllerShouldContinue(_ adLoadFlowController: AdLoadFlowController) -> Bool
}
