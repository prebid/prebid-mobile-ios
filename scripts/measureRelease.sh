#!/usr/bin/env bash
# Measure the same core Swift package that syncSPM.sh prepares for publication.
set -euo pipefail
cd "$(dirname "$0")/.."
source ./scripts/simulator.sh

work="$PWD/.build/release-metrics"
mkdir -p "$work/core"
rm -f "$work/report.md"
./scripts/syncSPM.sh core . "$work/core"
rsync -a scripts/release-metrics/{Probe.swift,ReleaseMetrics.xcodeproj} "$work/"

build_probe() {
    xcodebuild -quiet -project "$work/ReleaseMetrics.xcodeproj" \
        -configuration Release -derivedDataPath "$work/build" \
        -scheme "$1" -destination "$2" ARCHS=arm64 "${@:3}" build
}

for app in BaseApp CoreApp; do
    build_probe "$app" 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO \
        DEPLOYMENT_POSTPROCESSING=YES STRIP_INSTALLED_PRODUCT=YES
    build_probe "$app" 'generic/platform=iOS Simulator'
done

create_test_simulator "$PREBID_SIMULATOR_NAME-ReleaseMetrics"
boot_test_simulator
products="$work/build/Build/Products"
for app in BaseApp CoreApp; do
    # Bounded like the other simctl calls, so that a stalled CoreSimulator cannot hold the runner.
    simulator_run_with_timeout 300 xcrun simctl install "$SIMULATOR_ID" \
        "$products/Release-iphonesimulator/$app.app"
done
python3 scripts/release-metrics/measure.py "$products/Release-iphoneos" "$SIMULATOR_ID" "${1:-}" > "$work/report.md"
cat "$work/report.md"
