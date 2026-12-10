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

/// A button that takes taps in an area of at least `TAP_TARGET_SIZE_MIN` on each side, centred on
/// the button, while it is drawn at its own size. A 25pt close button still takes a tap up to 9.5pt
/// outside its frame. The area does not reach past the button's superviews, so at the edge of the
/// ad it grows inwards only.
class TapTargetButton: UIButton {

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        super.point(inside: point, with: event) || tapTargetBounds.contains(point)
    }

    /// The button's bounds, grown on each axis where they are shorter than `TAP_TARGET_SIZE_MIN`.
    var tapTargetBounds: CGRect {
        let minimum = PrebidConstants.TAP_TARGET_SIZE_MIN
        let dx = max(0, (minimum - bounds.width) / 2)
        let dy = max(0, (minimum - bounds.height) / 2)
        return bounds.insetBy(dx: -dx, dy: -dy)
    }
}

/// A view that holds tap target buttons smaller than itself needs to be, such as the 24pt mute
/// controls. Hit testing stops at a view that rejects the point, so this one accepts any point a
/// visible subview accepts, and the tap goes on to that subview.
class TapTargetContainerView: UIView {

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        if super.point(inside: point, with: event) {
            return true
        }

        return subviews.contains { subview in
            subview.takesTouches && subview.point(inside: convert(point, to: subview), with: event)
        }
    }
}

extension UIView {

    /// The topmost tap target button among this view's descendants whose frame, not the larger area
    /// around it that also takes taps, contains `point` in this view's coordinates. The subviews are
    /// searched as hit testing walks them: front to back, past views that take no touches or reject
    /// the point.
    func tapTargetButton(drawnAt point: CGPoint, with event: UIEvent?) -> TapTargetButton? {
        for subview in subviews.reversed() where subview.takesTouches {
            let subviewPoint = convert(point, to: subview)
            if let button = subview as? TapTargetButton {
                if button.bounds.contains(subviewPoint) {
                    return button
                }
            } else if subview.point(inside: subviewPoint, with: event),
                      let button = subview.tapTargetButton(drawnAt: subviewPoint, with: event) {
                return button
            }
        }

        return nil
    }

    /// Whether hit testing looks at this view at all.
    fileprivate var takesTouches: Bool {
        !isHidden && isUserInteractionEnabled && alpha > 0.01
    }
}
