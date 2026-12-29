import SwiftUI
#if WITH_PREBID
import PrebidMobile
#endif

@main
struct Probe: App {
    init() {
        #if WITH_PREBID
        #if targetEnvironment(simulator)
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
        let elapsed = DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds
        // Require the main queue to remain responsive after initialization.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            print("PREBID_READY \(Prebid.shared.version) \(elapsed)")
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
