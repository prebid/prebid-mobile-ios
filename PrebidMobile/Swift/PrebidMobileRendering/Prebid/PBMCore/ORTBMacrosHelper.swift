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

class ORTBMacrosHelper: NSObject {
    
    let macroValues: [String : String]
    
    init(bidPrice: NSNumber) {
        macroValues = [
            "AUCTION_PRICE": bidPrice.stringValue,
        ]
    }
        
    convenience init(bid: Bid) {
        self.init(bid: bid.bid)
    }

    /// `${AUCTION_PRICE}` is the bidder's own bid, `ext.origbidcpm`. It is in the bidder's currency
    /// (`ext.origbidcur`), so it differs from `price` after currency conversion as well as after Prebid Server's
    /// bid adjustments: a 1.00 EUR bid in a USD auction gives 1, not the converted price. OpenRTB 2.6 defines the
    /// macro as the clearing price "using the same currency and units as the bid". Uses `price` when
    /// `ext.origbidcpm` is missing or zero.
    convenience init(bid: ORTBBid<ORTBBidExt>) {
        let originalPrice = bid.ext?.origbidcpm.flatMap { $0.doubleValue != 0 ? $0 : nil }
        self.init(bidPrice: originalPrice ?? bid.price ?? 0.0)
    }
    
    func replaceMacros(in sourceString: String?) -> String? {
        guard var mutatedString = sourceString else {
            return nil
        }
        
        macroValues.forEach { key, value in
            // replace `${AUCTION_PRICE}`
            mutatedString = mutatedString.replacingOccurrences(of: "${\(key)}", with: value)
            
            // replace `${AUCTION_PRICE:B64}`
            if let base64Value = value.data(using: .utf8)?.base64EncodedString() {
                mutatedString = mutatedString.replacingOccurrences(of: "${\(key):B64}", with: base64Value)
            }
        }
        return mutatedString;
    }
    
}
