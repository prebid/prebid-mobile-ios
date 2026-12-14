#!/usr/bin/env bash

cd "$(dirname "$0")/.."

usage() {
  cat <<'USAGE'
Usage: testInternalTestApp.sh --gma | --smoke-ui

  --gma       Check the SDK against the Google Mobile Ads SDK the workspace links
              (InternalTestAppTests: GMAApiAvailabilityTests, PrebidGMASDKTests).
  --smoke-ui  Load one ad of each format and ad server from Prebid Server and check
              that it is shown (InternalTestAppUITests: SmokeUITests). Needs network.
USAGE
}

case "$1" in
  --gma)
    TEST="GMA integration"
    ONLY_TESTING=(
      -only-testing:InternalTestAppTests/GMAApiAvailabilityTests
      -only-testing:InternalTestAppTests/PrebidGMASDKTests
    )
    ;;
  --smoke-ui)
    TEST="Smoke UI"
    ONLY_TESTING=(-only-testing:InternalTestAppUITests/SmokeUITests)
    ;;
  -h|--help)
    usage
    exit 0
    ;;
  *)
    usage >&2
    exit 2
    ;;
esac

# Set bash script to exit immediately if any commands fail.
set -e

GREEN='\033[0;32m'
NC='\033[0m' # No Color

echo -e "\n\n${GREEN}RUN INTERNAL TEST APP ${TEST} TESTS${NC}\n\n"

echo -e "\n${GREEN}Creating simulator${NC} \n"
source ./scripts/simulator.sh
create_test_simulator
# Complete first-boot migration before launching the app. A boot that runs out of time leaves
# diagnostics under generated/log/simulator-diagnostics/, which CI uploads.
boot_test_simulator

./scripts/resolveDependencies.sh

echo -e "\n\n${GREEN}Building InternalTestApp for testing${NC}\n\n"

xcodebuild \
    -workspace PrebidMobile.xcworkspace \
    -derivedDataPath "$PWD/.build/internal-test-app-tests" \
    -clonedSourcePackagesDirPath "$PWD/.swiftpm-cache" \
    -disableAutomaticPackageResolution \
    -scheme InternalTestApp \
    -sdk iphonesimulator \
    -configuration Debug \
    -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
    -destination-timeout 60 \
    build-for-testing

echo -e "\n\n${GREEN}Running ${TEST} tests${NC}\n\n"

# `set -e` would abort the script on a failing xcodebuild before the report below runs,
# so take the exit status explicitly and keep the diagnostic reachable.
TEST_STATUS=0
xcodebuild \
    -workspace PrebidMobile.xcworkspace \
    -derivedDataPath "$PWD/.build/internal-test-app-tests" \
    -clonedSourcePackagesDirPath "$PWD/.swiftpm-cache" \
    -disableAutomaticPackageResolution \
    -scheme InternalTestApp \
    -parallel-testing-enabled NO \
    -sdk iphonesimulator \
    -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
    -destination-timeout 60 \
    "${ONLY_TESTING[@]}" \
    -test-iterations 2 \
    -retry-tests-on-failure \
    test-without-building || TEST_STATUS=$?

if [[ ${TEST_STATUS} == 0 ]]; then
    echo "✅ ${TEST} Tests Passed"
else
    echo "🔴 ${TEST} Tests Failed"
    exit 1
fi
