import SwiftUI
#if WITH_PREBID
import PrebidMobile
#endif

@main
struct Probe: App {
    init() {
        #if WITH_PREBID
        var serverURL = "https://example.invalid/openrtb2/auction"
        #if targetEnvironment(simulator)
        let arguments = ProcessInfo.processInfo.arguments
        if let domain = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: domain)
        }
        // Match the fixture in SetupTests.seedUserAgent(). A process exits after
        // the one-second check, potentially before its WebKit callback. Prepare
        // each sample independently, outside the interval being measured.
        if arguments.contains("--cached") {
            let version = UIDevice.current.systemVersion
            let agent = "Mozilla/5.0 (iPhone; CPU iPhone OS "
                + version.replacingOccurrences(of: ".", with: "_")
                + " like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148"
            UserDefaults.standard.set([version: agent], forKey: "PBMUserAgentService_UserAgentStore")
        }
        let port = arguments.contains("--bid") ? arguments.last.flatMap { UInt16($0) } : nil
        if let port {
            serverURL = "http://127.0.0.1:\(port)/openrtb2/auction"
        }
        // Measure the initial queue drain separately from later display callbacks.
        var queueReached = DispatchTime.now()
        DispatchQueue.main.async { queueReached = .now() }
        let start = DispatchTime.now()
        #endif
        Prebid.shared.shouldDisableStatusCheck = true
        var initialized = false
        do {
            try Prebid.initializeSDK(serverURL: serverURL) { status, error in
                initialized = status == .serverStatusSkipped && error == nil
            }
        } catch {
            fatalError("Initialization failed: \(error)")
        }
        precondition(initialized, "Expected the SDK to skip the server status check")
        #if targetEnvironment(simulator)
        let returned = DispatchTime.now()
        let cache = UserAgentService.shared.userAgent.isEmpty ? "cold" : "cached"
        if port != nil {
            measureFirstBid(cache: cache)
            return
        }
        var queued: UInt64 = 0
        DispatchQueue.main.async { queued = nanoseconds(from: queueReached, to: .now()) }
        // A blocked main thread delays this block. measure.py checks how late it ran.
        DispatchQueue.main.asyncAfter(deadline: returned + 1) {
            let responded = nanoseconds(from: returned, to: .now())
            print("PREBID_PREWARM \(!UserAgentService.shared.userAgent.isEmpty)")
            print("PREBID_READY \(Prebid.shared.version) \(cache) \(nanoseconds(from: start, to: returned)) \(queued) \(responded)")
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

#if WITH_PREBID && targetEnvironment(simulator)
// Use a separate process so bidding cannot change the startup or binary size samples.
private func measureFirstBid(cache: String) {
    Prebid.shared.prebidServerAccountId = "probe"
    let banner = BannerAdUnit(configId: "probe", size: CGSize(width: 320, height: 50))
    let start = DispatchTime.now()
    banner.fetchDemand { info in
        let elapsed = nanoseconds(from: start, to: .now())
        withExtendedLifetime(banner) {
            let outcome: String
            switch info.resultCode {
            case .prebidDemandNoBids: outcome = "ok"
            case .prebidDemandTimedOut: outcome = "timeout"
            default: outcome = "error-\(info.resultCode.rawValue)"
            }
            print("PREBID_BID \(cache) \(outcome) \(elapsed)")
            exit(EXIT_SUCCESS)
        }
    }
}
#endif
