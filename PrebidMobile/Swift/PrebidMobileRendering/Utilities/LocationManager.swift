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
    
import UIKit
import CoreLocation

extension CLLocationManager: LocationManagerProtocol {}

class LocationManager: NSObject {
    
    static let shared = LocationManager()
    
    var locationUpdatesEnabled = true {
        didSet {
            if locationUpdatesEnabled {
                startLocationUpdates()
            } else {
                stopLocationUpdates()
                location = nil
            }
        }
    }
    
    var coordinates: CLLocationCoordinate2D {
        guard let location else { return kCLLocationCoordinate2DInvalid }
        return coordinatesAreValid ? location.coordinate : kCLLocationCoordinate2DInvalid
    }
    
    var coordinatesAreValid: Bool {
        return location?.isValid ?? false
    }
    
    var horizontalAccuracy: CLLocationAccuracy {
        guard let location else { return -1 }
        return coordinatesAreValid ? location.horizontalAccuracy : -1
    }
    
    var timestamp: Date? {
        coordinatesAreValid ? location?.timestamp : nil;
    }
    
    private var internalLocationManager: LocationManagerProtocol?
    
    private var _authorizationStatus: CLAuthorizationStatus = .notDetermined
    var latestAuthorizationStatus: CLAuthorizationStatus {
        get {
            queue.sync {
                _authorizationStatus
            }
        }
        set {
            queue.async(flags: .barrier) {
                self._authorizationStatus = newValue
            }
        }
    }
    
    private var _location: CLLocation?
    var location: CLLocation? {
        get {
            queue.sync {
                _location
            }
        }
        set {
            queue.async(flags: .barrier) {
                self._location = newValue
            }
        }
    }
    
    private var _isLocationUpdating = false
    private var isLocationUpdating: Bool {
        get {
            queue.sync {
                _isLocationUpdating
            }
        }
        set {
            queue.async(flags: .barrier) {
                self._isLocationUpdating = newValue
            }
        }
    }
    
    private let queue = DispatchQueue(label: "PBMLocationManager", attributes: .concurrent)
    
    override convenience init() {
        self.init(makeLocationManager: { CLLocationManager() })
    }
    
    // Builds the location manager on the main queue, where `CLLocationManager` has to be built,
    // and sets up with it there.
    init(makeLocationManager: @escaping () -> LocationManagerProtocol) {
        super.init()
        
        DispatchQueue.main.async {
            self.setup(with: makeLocationManager())
        }
    }
    
    // Uses the given location manager instead of the `CLLocationManager` that `shared` sets up.
    // `locationManager` should be initialized from main thread only.
    init(locationManager: LocationManagerProtocol) {
        super.init()
        setup(with: locationManager)
    }
    
    deinit {
        NotificationCenter.default.removeObserver(
            self,
            name: UIApplication.didEnterBackgroundNotification,
            object: UIApplication.shared
        )
        
        NotificationCenter.default.removeObserver(
            self,
            name: UIApplication.willEnterForegroundNotification,
            object: UIApplication.shared
        )
    }
    
    func startLocationUpdates() {
        guard !isLocationUpdating else {
            return
        }
        
        guard locationUpdatesEnabled else {
            return
        }
        
        guard latestAuthorizationStatus.isAuthorized else {
            return
        }
        
        isLocationUpdating = true
        
        DispatchQueue.main.async {
            self.internalLocationManager?.startUpdatingLocation()
        }
    }
    
    func stopLocationUpdates() {
        guard isLocationUpdating else {
            return
        }
        
        isLocationUpdating = false
        
        DispatchQueue.main.async {
            self.internalLocationManager?.stopUpdatingLocation()
        }
    }
    
    private func setup(with locationManager: LocationManagerProtocol) {
        internalLocationManager = locationManager
        internalLocationManager?.distanceFilter = PrebidConstants.DISTANCE_FILTER
        internalLocationManager?.desiredAccuracy = kCLLocationAccuracyHundredMeters
        internalLocationManager?.delegate = self
        
        startLocationUpdates()
        
        // `location` may already hold a fix (for example when the app uses significant location
        // updates), but reading it can block the main thread, so both flags gate the read.
        if Prebid.shared.readsCachedLocationOnStart,
           locationUpdatesEnabled,
           let existingLocation = internalLocationManager?.location,
           existingLocation.isValid {
            location = existingLocation
        }
        
        NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: UIApplication.shared,
            queue: .main
        ) { [weak self] _ in
            self?.stopLocationUpdates()
        }
        
        // Re-activate location updates when the application comes back to the foreground.
        NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: UIApplication.shared,
            queue: .main
        ) { [weak self] _ in
            self?.startLocationUpdates()
        }
    }
}

// MARK: - CLLocationManagerDelegate
extension LocationManager: CLLocationManagerDelegate {
    
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let newLocation = locations.last
        if newLocation?.isValid == true {
            self.location = newLocation
        }
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        stopLocationUpdates()
    }
    
    func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        latestAuthorizationStatus = status
        
        if latestAuthorizationStatus.isAuthorized {
            startLocationUpdates()
        }
    }
}
