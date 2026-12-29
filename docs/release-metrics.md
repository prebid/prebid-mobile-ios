# iOS core SDK release measurements

The [SPM release workflow](../.github/workflows/SPM.yml) measures the candidate core
Swift package before pushing either package. After the published demo builds, it
appends one table to the generated notes shared by the main, core and adapters
repositories. The figures cover **PrebidMobile including OM SDK**. They exclude
adapters, mediation SDKs and application-specific integration code.

## How to read the figures

- **Added binary size** is the difference in uncompressed bytes between two
  stripped, unsigned arm64 iPhoneOS Release builds of the same small SwiftUI app.
  We sum the app executable and the binaries of embedded frameworks in each build.
  Only CoreApp links the local package and calls the initializer. This excludes
  resources, signatures added by distribution and debug symbols. The result depends
  on the linker and the APIs an app uses. For download and installation sizes,
  use [Apple's app thinning size report](https://developer.apple.com/documentation/xcode/reducing-your-app-s-size).
- **Startup cost** is the median main-thread elapsed time across successful
  launches. The monotonic clock starts before the first access to `Prebid.shared`
  and stops when `Prebid.initializeSDK` returns. The probe disables the server
  status check, checks for `serverStatusSkipped` and makes no ad request. This
  measures synchronous work, including scheduling background work. It excludes
  loading the app, waiting for JavaScript downloads and time to first ad.
- **Startup stability** counts how many of 20 fresh processes report successful
  initialization from the main queue one second later. All launches use the same
  installation on a newly created simulator, so disk caches can persist between
  runs. We first launch the app without the SDK to check simulator readiness.
  The first SDK launch counts. There are no retries. A failed launch or missing
  marker counts against the total and contributes no timing. A simulator launch
  timeout (180 seconds) invalidates the run because the app may never have started.
  Simulator failures can affect the count. This check covers startup only and
  provides no estimate of production crash rates.

Compare results from similar Xcode versions, simulator runtimes and hosts.
[Apple describes the limits of simulator performance measurements](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices).
Measure on the devices and integration path your app uses before setting a budget.

## Reproduce a release

From the source checkout for the version of interest, on an Apple silicon Mac
with Xcode and an iOS simulator runtime installed, run

```sh
./scripts/measureRelease.sh
```

The script stages the core package with `syncSPM.sh`, builds the standalone
[probe](../scripts/release-metrics/Probe.swift) and writes
`.build/release-metrics/report.md`. It prints each launch outcome to the log.
The simulator uses the shared [test settings](../scripts/simulator.sh) with a
`-ReleaseMetrics` suffix. The script deletes it on exit.

Pull requests that change the measurement scripts or SPM publishing workflow
run the probe and show the table in the GitHub Actions job summary.
The release workflow passes the release version as the first argument. A runtime SDK version
mismatch, a nonpositive size difference or no successful startup samples stops
verification before publication. No publisher data is collected.

Run the report tests without building the apps with
`python3 -B -m unittest discover -s scripts/release-metrics`.
