"""Measure the Release probe and write a Markdown section for GitHub releases."""

import json
import platform
import re
import statistics
import subprocess
import sys
from pathlib import Path

LAUNCHES = 20


def binary_size(app):
    # iOS frameworks contain a binary with the same name as the framework.
    binaries = [app / app.stem]
    binaries.extend(folder / folder.stem for folder in (app / "Frameworks").glob("*.framework"))
    return sum(binary.stat().st_size for binary in binaries)


def simulator_description(udid):
    devices = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "-j"]))["devices"]
    for runtime, entries in devices.items():
        for device in entries:
            if device["udid"] == udid:
                model = device["deviceTypeIdentifier"].split(".")[-1].replace("-", " ")
                version = runtime.split("iOS-")[-1].replace("-", ".")
                return f"{model}, iOS {version}"
    raise ValueError(f"Simulator {udid} not found")


def run_app(udid, app):
    command = ["xcrun", "simctl", "launch", "--console", "--terminate-running-process",
               udid, f"org.prebid.metrics.{app}"]
    # A timeout can occur in the simulator's loader before the app starts.
    # Propagate it instead of attributing an infrastructure stall to the SDK.
    return subprocess.run(command, capture_output=True, text=True, timeout=180)


def launch(udid, version):
    result = run_app(udid, "CoreApp")
    match = re.search(r"^PREBID_READY (\S+) ([1-9][0-9]*)$", result.stdout, re.MULTILINE)
    if result.returncode or not match:
        print(result.stdout, result.stderr, file=sys.stderr)
        return None
    if version and match[1] != version:
        raise ValueError(f"Measured SDK {match[1]} does not match release {version}")
    return int(match[2]) / 1_000_000


def report(added_bytes, attempts, simulator, xcode):
    samples = [duration for duration in attempts if duration is not None]
    if added_bytes <= 0 or not samples:
        raise ValueError("Cannot report an empty size delta or zero successful launches")
    return f"""## iOS core SDK measurements

| Metric | Result |
| --- | --- |
| Added binary size (arm64 Release, including OM SDK) | {added_bytes / 2**20:.2f} MiB ({added_bytes:,} bytes) |
| Synchronous SDK startup (median of successful launches) | {statistics.median(samples):.2f} ms |
| Startup stability (initialized and responsive after 1 second) | {len(samples)}/{len(attempts)} launches |

Size compares uncompressed binaries of the same app with and without the core Swift package. Adapters are excluded.
Each launch used a new process on the {simulator} simulator ({xcode}, {platform.machine()} host).
Timing covers first SDK access through the return of `initializeSDK` with the server status check disabled.
This startup check does not measure production crash rates.
"""


def measure_startup(udid, version):
    # bootstatus can finish before the simulator can launch a SwiftUI app.
    baseline = run_app(udid, "BaseApp")
    if baseline.returncode or "BASELINE_READY" not in baseline.stdout.splitlines():
        raise RuntimeError(f"Baseline app failed to launch: {baseline.stdout} {baseline.stderr}")
    attempts = []
    for number in range(1, LAUNCHES + 1):
        duration = launch(udid, version)
        outcome = f"{duration:.3f} ms" if duration is not None else "failed"
        print(f"Launch {number}/{LAUNCHES}: {outcome}", file=sys.stderr)
        attempts.append(duration)
    return attempts


def main(products, udid, version):
    added_bytes = binary_size(products / "CoreApp.app") - binary_size(products / "BaseApp.app")
    simulator = simulator_description(udid)
    xcode = subprocess.check_output(["xcodebuild", "-version"], text=True).splitlines()[0]
    print(report(added_bytes, measure_startup(udid, version), simulator, xcode))


if __name__ == "__main__":
    main(Path(sys.argv[1]), sys.argv[2], sys.argv[3])
