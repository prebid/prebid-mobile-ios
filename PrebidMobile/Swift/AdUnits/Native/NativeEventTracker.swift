/*   Copyright 2018-2019 Prebid.org, Inc.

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

/// Class representing an event tracker for native ads, sent in the request (OpenRTB Native 1.2, section 4.7).
///
/// For in-app native ads, which the SDK returns as `NativeAd` and the app draws with its own views, the SDK fires
/// `EventTracking.Image` trackers for `EventType.Impression` and `EventType.ViewableImpression50`, once the ad's view
/// has been at least 50% visible for one second.
///
/// The only JavaScript trackers that run for these ads are Open Measurement verification scripts. They have the custom
/// event 555, as in the IAB guidance "OpenRTB support for OMSDK", and the SDK runs them in an OM SDK session for the
/// ad's view. Request them with `EventType(integerLiteral: 555)` and `EventTracking.js`. The SDK skips other JavaScript
/// trackers, which have no page to run in, and the other events, so request only `EventTracking.Image` for the
/// impression events.
///
/// For native ads drawn by the Prebid Universal Creative in the ad server's web view, trackers are up to the creative,
/// not the SDK.
@objc public class NativeEventTracker: NSObject {
    
    /// The type of event being tracked.
    var event: EventType
    
    /// List of event tracking methods to be used.
    var methods: Array<EventTracking>
    
    /// Optional custom extensions or metadata.
    var ext: AnyObject?
    
    /// Initializes a new `NativeEventTracker` instance.
    /// - Parameters:
    ///   - event: The event type to track.
    ///   - methods: The methods used for tracking the event.
    @objc
    public init(event: EventType, methods: Array<EventTracking>) {
        self.event = event
        self.methods = methods
    }
    
    /// Returns a dictionary representation of the event tracker.
    /// - Returns: A dictionary containing the event type and tracking methods.
    func getEventTracker() -> [AnyHashable: Any] {
        var methodsList:[Int] = []
        
        for method:EventTracking in methods {
            methodsList.append(method.value)
        }
        
        let event = [
            "event": self.event.value,
            "methods": methodsList
            ] as [String : Any]
        
        return event
    }
}

/// Class representing different event types.
public class EventType: SingleContainerInt {
    @objc
    public static let Impression = EventType(1)

    @objc
    public static let ViewableImpression50 = EventType(2)

    @objc
    public static let ViewableImpression100 = EventType(3)

    @objc
    public static let ViewableVideoImpression50 = EventType(4)

    @objc
    public static let Custom = EventType(500)
}

/// Native event tracking type. In-app native ads (`NativeAd`) support `Image`, and `js` only for Open Measurement
/// verification scripts (event 555).
public class EventTracking: SingleContainerInt {
    
    /// Represents image-based event tracking: a pixel requested with an HTTP GET.
    @objc public static let Image = EventTracking(1)
    
    /// Represents JavaScript-based event tracking. For in-app native ads (`NativeAd`), only Open Measurement verification
    /// scripts (event 555) run. Other JavaScript trackers are skipped.
    @objc public static let js = EventTracking(2)
    
    /// Represents a custom event tracking method.
    @objc public static let Custom = EventTracking(500)
}
