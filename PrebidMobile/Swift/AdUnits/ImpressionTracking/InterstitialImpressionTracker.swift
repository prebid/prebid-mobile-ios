/*   Copyright 2018-2024 Prebid.org, Inc.
 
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

import WebKit

/// Schedules an observer for interstitial views and, upon detection, activates the viewability tracker.
class InterstitialImpressionTracker: PrebidImpressionTrackerProtocol {
    
    private var interstitialObserver: InterstitialObserver?
    private var viewabilityTracker: CreativeViewabilityTracker?
    
    private var eventManager: EventManager?
    private var payload: PrebidImpressionTracker.Payload?
    
    private var pollingInterval: TimeInterval {
        0.2
    }
    
    func start(in view: UIView) {
        // The timer keeps a replaced observer alive, and it would find the same ad again.
        stopObserving()
        
        interstitialObserver = InterstitialObserver(window: view as? UIWindow) { [weak self] view in
            self?.attachViewabilityTracker(to: view)
        }
        
        interstitialObserver?.start()
    }
    
    func stop() {
        stopObserving()
        payload = nil
        eventManager = nil
    }
    
    private func stopObserving() {
        interstitialObserver?.stop()
        viewabilityTracker?.stop()
    }
    
    private func attachViewabilityTracker(to view: UIView) {
        viewabilityTracker = Factory.createCreativeViewabilityTracker(
            view: view,
            pollingTimeInterval: pollingInterval,
            onExposureChange: { [weak self, weak view] _, viewExposure in
                guard let self, let view, viewExposure.exposureFactor > 0 else { return }
                
                self.trackImpression(in: view)
            }
        )
        
        viewabilityTracker?.start()
    }
    
    // Internal for tests: they run without a host app, where a view never counts as exposed.
    func trackImpression(in view: UIView) {
        // Not `stop()`: the callback below still needs the payload and the event manager.
        stopObserving()
        
        // Ensure that we found Prebid creative
        AdViewUtils.findPrebidCacheID(view) { [weak self] result in
            guard let self = self, let eventManager = self.eventManager else { return }
            
            switch result {
            case .success(let foundCacheID):
                if let creativeCacheID = self.payload?.cacheID, foundCacheID == creativeCacheID {
                    // A bid is billed once, even if its ad is found again.
                    self.payload = nil
                    eventManager.trackEvent(.impression)
                }
            case .failure(let error):
                Log.warn(error.localizedDescription)
            }
        }
    }
    
    func register(payload: PrebidImpressionTracker.Payload) {
        self.payload = payload
    }
    
    func register(eventManager: EventManager) {
        self.eventManager = eventManager
    }
}
