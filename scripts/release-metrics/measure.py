"""Measure the Release probe and write a Markdown section for GitHub releases."""

import json
import os
import platform
import re
import statistics
import subprocess
import sys
from pathlib import Path
from typing import NamedTuple

LAUNCHES = 20
CACHE_STATES = ("cold", "cached")
# The probe asks for a main-queue turn 1 second after initialization returns. If the turn comes
# later than this many seconds, the main thread was blocked. Android reports an app as not
# responding after the same time. A lower limit also counts the delays of a busy host.
RESPONSE_LIMIT = 5


class Startup(NamedTuple):
    synchronous: float  # milliseconds until initializeSDK returns
    queued: float  # milliseconds of main-queue work that initialization leaves behind


def binary_size(app):
    # iOS frameworks contain a binary with the same name as the framework.
    binaries = [app / app.stem]
    binaries.extend(folder / folder.stem for folder in (app / "Frameworks").glob("*.framework"))
    return sum(binary.stat().st_size for binary in binaries)


def simulator_description(udid):
    listing = subprocess.check_output(["xcrun", "simctl", "list", "devices", "-j"], timeout=60)
    devices = json.loads(listing)["devices"]
    for runtime, entries in devices.items():
        for device in entries:
            if device["udid"] == udid:
                model = device["deviceTypeIdentifier"].split(".")[-1].replace("-", " ")
                version = runtime.split("iOS-")[-1].replace("-", ".")
                return f"{model}, iOS {version}"
    raise ValueError(f"Simulator {udid} not found")


def run_app(udid, app, *arguments):
    command = ["xcrun", "simctl", "launch", "--console", "--terminate-running-process",
               udid, f"org.prebid.metrics.{app}", *arguments]
    # A timeout can occur in the simulator's loader before the app starts.
    # Propagate it instead of attributing an infrastructure stall to the SDK.
    return subprocess.run(command, capture_output=True, text=True, timeout=180)


def launch(udid, version, cache="cold"):
    result = run_app(udid, "CoreApp", f"--{cache}")
    match = re.search(r"^PREBID_READY (\S+) (cold|cached) ([1-9][0-9]*) ([0-9]+) ([0-9]+)$", result.stdout, re.MULTILINE)
    if result.returncode or not match:
        print(result.stdout, result.stderr, file=sys.stderr)
        return None
    if version and match[1] != version:
        raise ValueError(f"Measured SDK {match[1]} does not match release {version}")
    if match[2] != cache:
        print(f"Expected {cache} user agent, observed {match[2]}", file=sys.stderr)
        return None
    if cache == "cold" and "PREBID_PREWARM false" in result.stdout.splitlines():
        print("User agent still pending at the responsiveness check", file=sys.stderr)
    synchronous, queued, response = (int(match[index]) / 1_000_000 for index in (3, 4, 5))
    if response > RESPONSE_LIMIT * 1000:
        print(f"The main thread responded after {response:.0f} ms", file=sys.stderr)
        return None
    return Startup(synchronous, queued)


def report(added_bytes, attempts, simulator, xcode):
    if added_bytes <= 0:
        raise ValueError("Cannot report an empty size delta")
    rows = []
    for cache in CACHE_STATES:
        samples = [startup for startup in attempts[cache] if startup is not None]
        if not samples:
            raise ValueError(f"No successful {cache} launches")
        sync = statistics.median(s.synchronous for s in samples)
        queued = statistics.median(s.queued for s in samples)
        rows.append(f"| {cache.capitalize()} | {sync:.2f} ms | {queued:.2f} ms | {len(samples)}/{len(attempts[cache])} |")
    table = "\n".join(rows)
    return f"""## iOS core SDK measurements

**Added binary size** is {added_bytes / 2**20:.2f} MiB ({added_bytes:,} bytes) for arm64 Release including OM SDK.
Size compares uncompressed binaries of the same app with and without the core Swift package. Adapters are excluded.

| User agent | Synchronous startup | Initial main queue work | Successful launches |
| --- | --- | --- | --- |
{table}

Each launch used a new process on the {simulator} simulator ({xcode}, {platform.machine()} host).
Each launch clears app settings. Cached launches seed an OS-specific user agent before timing.
Times are medians across successful launches. Synchronous startup covers first SDK access through the return of `initializeSDK` with the server status check disabled.
The queue interval excludes deferred WebKit work and bidding. A successful launch initialized and responded on the main thread within {RESPONSE_LIMIT} seconds.
This startup check does not measure production crash rates.
"""


def measure_startup(udid, version):
    # bootstatus can finish before the simulator can launch a SwiftUI app.
    baseline = run_app(udid, "BaseApp")
    if baseline.returncode or "BASELINE_READY" not in baseline.stdout.splitlines():
        raise RuntimeError(f"Baseline app failed to launch: {baseline.stdout} {baseline.stderr}")
    attempts = {cache: [] for cache in CACHE_STATES}
    for number in range(1, LAUNCHES + 1):
        for cache in CACHE_STATES:
            startup = launch(udid, version, cache)
            outcome = f"{startup.synchronous:.3f} ms, then {startup.queued:.3f} ms queued" if startup else "failed"
            print(f"{cache} launch {number}/{LAUNCHES}: {outcome}", file=sys.stderr)
            attempts[cache].append(startup)
    return attempts


def main(products, udid, version):
    added_bytes = binary_size(products / "CoreApp.app") - binary_size(products / "BaseApp.app")
    simulator = simulator_description(udid)
    xcode = subprocess.check_output(["xcodebuild", "-version"], text=True, timeout=60).splitlines()[0]
    print(report(added_bytes, measure_startup(udid, version), simulator, xcode))
    if os.getenv("PREBID_MEASURE_FIRST_BID") == "1":
        from first_bid import measure_first_bid
        print(measure_first_bid(udid, run_app))


if __name__ == "__main__":
    main(Path(sys.argv[1]), sys.argv[2], sys.argv[3])
