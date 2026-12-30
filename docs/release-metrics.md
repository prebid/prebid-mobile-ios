# iOS core SDK release measurements

The [SPM release workflow](../.github/workflows/SPM.yml) measures the candidate
core Swift package in a job of its own, while it verifies and publishes the
packages. After the published demo builds, it appends the measurements to the generated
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
- **Initial main queue work** measures the gap between two main-queue markers
  enqueued just before and just after initialization. It includes Core Location
  setup and scheduling a display link on a cache miss. Other work interleaved
  between the markers can contribute. This interval excludes WebKit work
  deferred to a later display refresh. A reduction here does not imply the same
  reduction in total work, launch time or time to first ad.
- **Cold and cached** describe the user agent. Each of 20 pairs starts two
  fresh processes. Both clear the probe app's settings. The first leaves the
  cache empty. The second seeds the same OS-specific user-agent fixture as
  the unit tests before the timer starts. This isolates cache hits from WebKit
  callbacks that may still be pending when the preceding process exits.
  The probe checks the actual cache state as soon as initialization returns.
  A mismatched cache state counts as an unsuccessful sample for the requested
  group. Each group has its own medians and success count.
- **Startup stability** counts how many processes in each group initialize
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

## What publishers should expect

On a cache miss the SDK schedules a WebKit lookup on the second display-link
callback. This gives the app a refresh interval to draw. It does not guarantee
that the app has displayed a particular frame. An immediate bid starts the lookup
sooner or joins the existing one. WebKit still runs on the main thread and
can delay a later frame. A very early bid may spend some of its demand timeout
waiting for the user agent.

By default the SDK waits for location updates instead of synchronously reading
a cached fix. An early request may omit `device.geo`. To restore the previous
behavior, set `Prebid.shared.readsCachedLocationOnStart = true` before calling
`initializeSDK` or accessing `locationUpdatesEnabled`. The read can block the
main thread. Location permissions and the update setting still apply.

## Immediate first bid on pull requests

Run `PREBID_MEASURE_FIRST_BID=1 ./scripts/measureRelease.sh` to include the
separate PR benchmark. In five additional cold and cached pairs, the probe
calls `BannerAdUnit.fetchDemand` immediately after initialization. A server
on the Mac's loopback interface checks that the OpenRTB `device.ua` matches
the nonempty HTTP user agent and returns HTTP 204. The table shows the median
time from fetch to the no-bid callback and the timeout count. It excludes
banner construction, real auction latency and creative rendering. Timeouts
do not contribute to the median. If all requests time out, the report shows
no duration for that group. These samples never enter release notes.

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

Pull requests that change startup code, the measurement scripts, the package
manifest, the Xcode version or the workflows run the probe and show the table in the GitHub Actions
job summary. The release workflow passes the release version as the first
argument. A runtime SDK version mismatch, a nonpositive size difference or no
successful startup samples in either group fails the measurement, and the release notes then have
no table. No publisher data is collected.

Run the report tests without building the apps with
`python3 -B -m unittest discover -s scripts/release-metrics`.
