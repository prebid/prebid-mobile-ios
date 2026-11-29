#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Keep published consumer requirements out of the native development graph, so the
# published adapters' version ranges cannot constrain native vendor upgrades.
fail() { echo "🔴 $1" >&2; exit 1; }

CONSUMER=Example/PrebidDemo/PrebidDemo.xcodeproj/project.pbxproj

# The demo apps get the SDK from the published packages, so their project stays out of the
# native workspace: Xcode resolves one package graph per workspace.
if grep -q 'Example/PrebidDemo' PrebidMobile.xcworkspace/contents.xcworkspacedata; then
    fail "PrebidMobile.xcworkspace must not contain the demo project"
fi

# The committed lockfile is resolved with -onlyUsePackageVersionsFromResolvedFile, so a
# published Prebid package can only enter the native graph by appearing here.
if grep -q 'prebid-mobile-ios-\(sdk\|adapters\)' PrebidMobile.xcworkspace/xcshareddata/swiftpm/Package.resolved; then
    fail "The native workspace lockfile pins a published Prebid package"
fi
for package in prebid-mobile-ios-sdk prebid-mobile-ios-adapters; do
    grep -q "repositoryURL = \"https://github.com/prebid/$package.git\"" "$CONSUMER" ||
        fail "The demo apps must depend on the published $package package"
done
if grep -q 'repositoryURL = ".*\(google-mobile-ads\|AppLovin\)' "$CONSUMER"; then
    fail "The demo apps must take Google Mobile Ads and AppLovin from the adapters package"
fi

echo "✅ Native and published consumer package graphs are separate"
