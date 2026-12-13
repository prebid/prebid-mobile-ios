//
// Copyright 2018-2026 Prebid.org, Inc.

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

// A point in the timeline of a Linear creative: the `skipoffset` attribute of `<Linear>` and the
// `offset` attribute of a `progress` `<Tracking>` element. VAST 3.0 and later allow either a time
// (`HH:MM:SS` or `HH:MM:SS.mmm`) or a percentage of the creative's `<Duration>` (`n%`).
enum VastTimeOffset: Equatable {

    case seconds(TimeInterval)
    case percentage(Double)

    // Nil for a missing attribute, or for a percentage that is not a finite, non-negative number.
    // A time is read as `VastParser.parseTimeInterval(_:)` reads it, so every value that is not
    // a percentage keeps the meaning it had before percentages were supported.
    init?(_ string: String?) {
        guard let string else {
            return nil
        }

        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasSuffix("%") {
            let number = trimmed.dropLast().trimmingCharacters(in: .whitespaces)
            guard let percentage = Double(number), percentage.isFinite, percentage >= 0 else {
                return nil
            }
            self = .percentage(percentage)
        } else {
            self = .seconds(VastParser.timeInterval(from: string))
        }
    }

    // The offset in seconds from the start of a creative that lasts `duration` seconds. Nil for a percentage
    // when the duration is not known (0 or less): VAST 4.3, section 3.14.3, lets the player ignore the event.
    func seconds(inDuration duration: TimeInterval) -> TimeInterval? {
        switch self {
        case .seconds(let seconds):
            return seconds
        case .percentage(let percentage):
            return duration > 0 ? duration * percentage / 100 : nil
        }
    }
}

// A `progress` tracking URL with the offset its `<Tracking>` element gave.
struct VastProgressTrackingURL: Equatable {
    let offset: VastTimeOffset
    let url: String
}
