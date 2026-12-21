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

@objc(PBMVideoVerificationResource)
public class VideoVerificationResource: NSObject {
    
    var url: String?
    var vendorKey: String?
    var params: String?
    var apiFramework: String?
    
    var trackingEvents: VastTrackingEvents?

    var supportsOMID: Bool {
        guard let apiFramework, !apiFramework.isEmpty else {
            return true
        }
        return apiFramework.caseInsensitiveCompare("omid") == .orderedSame
    }
    
}

@objc(PBMVideoVerificationParameters)
public class VideoVerificationParameters: NSObject {
    
    var verificationResources = [VideoVerificationResource]()
    var autoPlay: Bool = false
    
}
