import SwiftUI
#if WITH_PREBID
import PrebidMobile
#endif

@main
struct Probe: App {
    init() {
        #if WITH_PREBID
        #if targetEnvironment(simulator)
        // The SDK caches the web view's user agent. Without that cache, every launch does the
        // same work as the first one after an install or an iOS update.
        if let domain = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: domain)
        }
        // The main queue runs its blocks in order, so the time between this block and the one
        // added after initialization is the work that initialization itself queued there.
        var queueReached = DispatchTime.now()
        DispatchQueue.main.async { queueReached = .now() }
        let start = DispatchTime.now()
        #endif
        Prebid.shared.shouldDisableStatusCheck = true
        var initialized = false
        do {
            try Prebid.initializeSDK(serverURL: "https://example.invalid/openrtb2/auction") { status, error in
                initialized = status == .serverStatusSkipped && error == nil
            }
        } catch {
            fatalError("Initialization failed: \(error)")
        }
        precondition(initialized, "Expected the SDK to skip the server status check")
        #if targetEnvironment(simulator)
        let returned = DispatchTime.now()
        var queued: UInt64 = 0
        DispatchQueue.main.async { queued = nanoseconds(from: queueReached, to: .now()) }
        // A blocked main thread delays this block. measure.py checks how late it ran.
        DispatchQueue.main.asyncAfter(deadline: returned + 1) {
            let responded = nanoseconds(from: returned, to: .now())
            print("PREBID_READY \(Prebid.shared.version) \(nanoseconds(from: start, to: returned)) \(queued) \(responded)")
            exit(EXIT_SUCCESS)
        }
        #endif
        #elseif targetEnvironment(simulator)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            print("BASELINE_READY")
            exit(EXIT_SUCCESS)
        }
        #endif
    }

    var body: some Scene {
        WindowGroup { Text("Release probe") }
    }
}

private func nanoseconds(from start: DispatchTime, to end: DispatchTime) -> UInt64 {
    end.uptimeNanoseconds - start.uptimeNanoseconds
}
