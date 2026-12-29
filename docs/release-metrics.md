# iOS core SDK release measurements

The [SPM release workflow](../.github/workflows/SPM.yml) measures the candidate
core Swift package in a job of its own, while it verifies and publishes the
packages. After the published demo builds, it appends one table to the generated
notes shared by the main, core and adapters repositories. Publishing does not
depend on the measurement. If it fails, the notes have no table. Re-run the failed
`measure` job to add it; this generates the notes again, so it replaces edits made
by hand. The figures cover **PrebidMobile including OM SDK**. They exclude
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
- **Main-thread work queued by startup** is the median time that the main thread
  spends on the blocks that initialization adds to the main queue, right after
  `initializeSDK` returns. It includes the web view that reads the user agent. The
  SDK stores the user agent, so an app creates that web view on its first launch
  after an install or an iOS update. The probe clears its settings before each
  launch, so every sample includes that work. It does not include work that a
  background task adds to the main queue later.
- **Startup stability** counts how many of 20 fresh processes initialize
  successfully and get a main-queue turn within five seconds after that. The
  probe asks for the turn with a delay of one second; a later turn means that
  something blocked the main thread. All launches use the same installation on a
  newly created simulator, so disk caches can persist between runs. We first
  launch the app without the SDK to check simulator readiness. The first SDK
  launch counts. There are no retries. A failed launch, a missing marker or a
  late main-queue turn counts against the total and contributes no timing. A
  simulator launch timeout (180 seconds) invalidates the run because the app may
  never have started. Simulator failures can affect the count. This check covers
  startup only and provides no estimate of production crash rates.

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

Pull requests that change the measurement scripts, the package manifest, the Xcode
version or the workflows run the probe and show the table in the GitHub Actions
job summary. The release workflow passes the release version as the first
argument. A runtime SDK version mismatch, a nonpositive size difference or no
successful startup samples fails the measurement, and the release notes then have
no table. No publisher data is collected.

Run the report tests without building the apps with
`python3 -B -m unittest discover -s scripts/release-metrics`.
