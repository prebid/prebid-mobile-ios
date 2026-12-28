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

/// The Open Measurement session of one native ad: runs the ad's verification scripts for the view that the app draws
/// the ad in.
///
/// OM SDK keeps a session until it is finished, and `NativeAd` has no method to finish it. So the session ends by
/// itself, on the first of these:
/// - the ad is deallocated;
/// - the view is deallocated;
/// - the view is registered for another ad, with or without verification scripts.
///
/// A view that only leaves the window keeps its session: a table view removes the rows that scroll out of the screen
/// and may show them again, and OM SDK can't resume a finished session.
///
/// The session keeps neither the view nor the ad alive.
final class NativeAdOMSession {

    /// Finishes the OM SDK session when it is released.
    private var session: OMSession?

    /// Starts the session and reports the ad as loaded. Call it on the main thread, as OM SDK requires.
    ///
    /// Fails when the ad has no usable script, or when OM SDK can't create a session. The ad works without one.
    init?(view: UIView, verificationParameters: VideoVerificationParameters, wrapper: OpenMeasurementWrapper) {
        guard let session = wrapper.initializeNativeDisplaySession(view, verificationParameters: verificationParameters) else {
            return nil
        }

        self.session = session
        session.start()
        session.eventTracker.trackEvent(.loaded)

        ViewMarker(self).attach(to: view)
    }

    deinit {
        finish()
    }

    /// Ends the session of the ad that the view showed before, if any. The view shows another ad now, so that session
    /// would measure the wrong one.
    static func endSession(of view: UIView) {
        ViewMarker.detach(from: view)
    }

    /// Reports the impression. The session is created as viewable, so call it once at least half of the view has been
    /// visible for one second.
    func trackImpression() {
        session?.eventTracker.trackEvent(.impression)
    }

    /// Ends the session. Does nothing if it has already ended.
    func finish() {
        guard !Thread.isMainThread else {
            session = nil
            return
        }

        // The app can release the ad on any thread. The reference is handed over, so that the last release, which
        // finishes the OM SDK session, happens on the main thread.
        let reference = session.map { Unmanaged.passRetained($0 as AnyObject) }
        session = nil
        DispatchQueue.main.async {
            reference?.release()
        }
    }
}

/// Belongs to the view and goes away with it, or when the view gets another ad. Both end the session.
private final class ViewMarker {

    private static var key: UInt8 = 0

    private weak var session: NativeAdOMSession?

    init(_ session: NativeAdOMSession) {
        self.session = session
    }

    deinit {
        session?.finish()
    }

    func attach(to view: UIView) {
        objc_setAssociatedObject(view, &Self.key, self, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }

    static func detach(from view: UIView) {
        objc_setAssociatedObject(view, &key, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }
}
