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

@objc(PBMVastTrackingEvents)
public class VastTrackingEvents: NSObject {
    
    public internal(set) var trackingEvents = [String : [String]]()
    public internal(set) var progressOffsets = [NSNumber]()
    
    // The `progress` URLs that have an `offset`, in document order, followed by those that
    // `addTrackingEvents(_:)` copied. Unlike `progressOffsets`, which reads a time such as
    // `00:00:05` as 0, each offset keeps its VAST meaning, a time or a percentage.
    private(set) var progressTrackingURLs = [VastProgressTrackingURL]()
    
    func addTrackingURL(_ url: String?,
                             event: String?,
                             attributes: [String : String]?) {
        guard let url, let event else {
            return
        }
        
        var urlsForEvent = trackingEvents[event] ?? []
        urlsForEvent.append(url)
        trackingEvents[event] = urlsForEvent
        
        // if it is a progress event add the offset attribute to progressOffsets
        if event == "progress", let attributes {
            progressOffsets.append((attributes["offset"].flatMap { Double($0) } ?? 0) as NSNumber)

            if let offset = VastTimeOffset(attributes["offset"]) {
                progressTrackingURLs.append(VastProgressTrackingURL(offset: offset, url: url))
            }
        }
    }
    
    func trackingURLs(forEvent event: String?) -> [String]? {
        event.flatMap { trackingEvents[$0] }
    }
    
    
    func addTrackingEvents(_ events: VastTrackingEvents?) {
        guard let events else {
            return
        }
        
        events.trackingEvents.forEach { event, urlArray in
            for url in urlArray {
                addTrackingURL(url, event: event, attributes: nil)
            }
        }

        // `addTrackingURL` gets no attributes here, so the offsets are copied separately.
        progressTrackingURLs.append(contentsOf: events.progressTrackingURLs)
    }
}
