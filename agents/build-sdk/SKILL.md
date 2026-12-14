---
name: build-sdk
description: Build all four Prebid Mobile XCFrameworks via buildPrebidMobile.sh
---

Build all Prebid Mobile XCFrameworks for distribution. Run from the repo root:

```bash
./scripts/buildPrebidMobile.sh
```

## What it does

1. Deletes any previous `generated/` directory.
2. Runs `scripts/resolveDependencies.sh` to fetch the committed SwiftPM versions into `.swiftpm-cache/`.
3. For each of four frameworks — `PrebidMobile`, `PrebidMobileGAMEventHandlers`,
   `PrebidMobileAdMobAdapters`, `PrebidMobileMAXAdapters` — it:
   - Archives for device (`iphoneos`, arm64) using scheme `Lib-<name>`
   - Archives for simulator (`iphonesimulator`, arm64 + x86_64) using scheme `Lib-<name>`
   - Bundles both archives + dSYMs into `generated/output/XC<name>.xcframework`
4. Runs `scripts/verifyXCFrameworkInterfaces.sh`, which typechecks every `.swiftinterface`
   in `generated/output/` with an empty module cache and dependencies from `.swiftpm-cache/artifacts/`, the way a consumer's compiler
   rebuilds the module. `xcodebuild` passes `-no-verify-emitted-module-interface`, so an
   interface that doesn't compile still archives cleanly; this step fails the build instead.
5. Prints the output path when done.

The `Lib-` prefix on scheme names avoids collision with auto-generated SPM schemes.

## Output

```
generated/output/
  XCPrebidMobile.xcframework            (~60 MB)
  XCPrebidMobileGAMEventHandlers.xcframework  (~21 MB)
  XCPrebidMobileAdMobAdapters.xcframework     (~22 MB)
  XCPrebidMobileMAXAdapters.xcframework       (~9 MB)
```

Each XCFramework contains an `ios-arm64` (device) and `ios-arm64_x86_64-simulator` slice.

## Logs

Build output is streamed to `generated/log/prebid_mobile_build.log`. On failure the
script prints the log path and exits non-zero.

## SPM

The SPM release is run by `.github/workflows/SPM.yml` on version tags. It uses these
scripts, in this order:

```bash
./scripts/verifySPM.sh      # build the demo apps against local copies of both packages; pushes nothing
./scripts/syncSPM.sh        # copy the package sources into a checkout of an SPM repo
./scripts/publishSPM.sh     # commit, push and tag that checkout
./scripts/buildPrebidSPM.sh # build the demo apps against the published packages
```

The demo apps, which consume the published packages, live in
`Example/PrebidDemo/PrebidDemo.xcodeproj`, outside the native workspace. `buildPrebidSPM.sh` uses `.build/spm-demo/` and `.swiftpm-spm-demo-cache/`.
`verifySPM.sh` instead creates a temporary workspace referencing that project, with
its own pins, package cache, and DerivedData. It never edits normal lockfiles.
PR checks also run this candidate verification, so a vendor-major update can be
validated before publishing the new adapters.

`verifySPM.sh` is meant for CI runners. SwiftPM records the local commit of each version
in its fingerprint store (`~/.swiftpm/security/fingerprints`) and then refuses that
version at any other commit on the same machine.
