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

    /// Asked when an auto-refresh tick reaches the flow, through
    /// `AdLoadFlowController.enqueueNextStepAttempt()`. Returning `false` refuses the tick.
    ///
    /// Not asked between the steps of a load in progress: once a load has started it runs
    /// to completion, so the app always gets a success or failure callback for it.
    func adLoadFlowControllerShouldContinue(_ adLoadFlowController: AdLoadFlowController) -> Bool
}
