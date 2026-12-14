#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Builds the demo apps the way a publisher's app gets the SDK: from the published SPM packages.
# The demo project has its own graph, build products, and package checkouts.
# Release verification can supply a temporary workspace containing this project.
if [[ -n "${PREBID_SPM_WORKSPACE:-}" ]]; then
    CONTAINER=(-workspace "$PREBID_SPM_WORKSPACE")
else
    CONTAINER=(-project "$PWD/Example/PrebidDemo/PrebidDemo.xcodeproj")
fi

DERIVED_DATA="${PREBID_SPM_DERIVED_DATA:-$PWD/.build/spm-demo}"

for scheme in PrebidDemoSwift PrebidDemoObjectiveC; do
    xcodebuild build \
        "${CONTAINER[@]}" \
        -scheme "$scheme" \
        -configuration Debug \
        -sdk iphonesimulator \
        -destination 'generic/platform=iOS Simulator' \
        -derivedDataPath "$DERIVED_DATA" \
        -clonedSourcePackagesDirPath "${PREBID_SPM_PACKAGES:-$PWD/.swiftpm-spm-demo-cache}" \
        "$@"

    # PrebidMobile loads OMSDK_Prebidorg.framework through @rpath, so the app has to embed it.
    # Xcode runs an app with the build products folder on the dyld search path, where the framework
    # always is, so an app that does not embed it still runs there and fails only on its own.
    app="$DERIVED_DATA/Build/Products/Debug-iphonesimulator/$scheme.app"
    if [[ ! -f "$app/Frameworks/OMSDK_Prebidorg.framework/OMSDK_Prebidorg" ]]; then
        echo "🔴 $scheme.app does not embed OMSDK_Prebidorg.framework; it would fail to launch outside Xcode." >&2
        exit 1
    fi
done

echo "✅ Demo apps build against the SPM packages"
