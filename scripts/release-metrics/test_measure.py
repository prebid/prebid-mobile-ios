import http.client
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import first_bid
import measure


class ReleaseMetricsTests(unittest.TestCase):
    @patch("measure.run_app")
    def test_unready_simulator_stops_before_sdk_measurements(self, run):
        run.return_value = subprocess.CompletedProcess([], 0, "app: 42\n", "")
        with self.assertRaisesRegex(RuntimeError, "Baseline"):
            measure.measure_startup("sim", "3.5.0")
        run.assert_called_once_with("sim", "BaseApp")

    def test_counts_executable_and_embedded_framework_without_metadata(self):
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory) / "Probe.app"
            framework = app / "Frameworks" / "OMSDK.framework"
            framework.mkdir(parents=True)
            (app / "Probe").write_bytes(b"app")
            (framework / "OMSDK").write_bytes(b"sdk")
            (framework / "Info.plist").write_bytes(b"metadata")
            self.assertEqual(measure.binary_size(app), 6)

    @patch("measure.subprocess.run")
    def test_reads_only_the_probe_marker_and_checks_version(self, run):
        run.return_value = subprocess.CompletedProcess(
            [], 0, "log\nPREBID_READY 3.5.0 cold 1234567 2500000 1001000000\napp: 42\n", "")
        self.assertEqual(measure.launch("sim", "3.5.0"), (1.234567, 2.5))
        with self.assertRaisesRegex(ValueError, "does not match"):
            measure.launch("sim", "3.5.1")

    @patch("measure.sys.stderr")
    @patch("measure.subprocess.run")
    def test_missing_result_and_failed_exit_are_unsuccessful(self, run, stderr):
        run.side_effect = [
            subprocess.CompletedProcess([], 0, "app: 42\n", ""),
            subprocess.CompletedProcess([], 1, "PREBID_READY 3.5.0 cold 1234567 2500000 1001000000\n", ""),
        ]
        for _ in range(2):
            self.assertIsNone(measure.launch("sim", "3.5.0"))

    @patch("measure.sys.stderr")
    @patch("measure.subprocess.run")
    def test_blocked_main_thread_is_unsuccessful(self, run, stderr):
        for response, successful in [(5_000_000_000, True), (5_000_000_001, False), (20_000_000_000, False)]:
            run.return_value = subprocess.CompletedProcess([], 0, f"PREBID_READY 3.5.0 cold 1234567 0 {response}\n", "")
            self.assertEqual(measure.launch("sim", "3.5.0") is not None, successful)

    @patch("measure.subprocess.run")
    def test_simulator_timeout_invalidates_the_run(self, run):
        run.side_effect = subprocess.TimeoutExpired([], 180)
        with self.assertRaises(subprocess.TimeoutExpired):
            measure.launch("sim", "3.5.0")

    def test_failed_launch_counts_only_towards_stability(self):
        attempts = [measure.Startup(4, 40), None, measure.Startup(2, 20), measure.Startup(50, 60), measure.Startup(1, 10)]
        report = measure.report(2**20, {"cold": attempts, "cached": [measure.Startup(1, 2)]}, "sim", "Xcode")
        self.assertIn("1.00 MiB (1,048,576 bytes)", report)
        self.assertIn("| Cold | 3.00 ms | 30.00 ms | 4/5 |", report)
        self.assertIn("| Cached | 1.00 ms | 2.00 ms | 1/1 |", report)

    def test_cannot_publish_empty_measurements(self):
        good = [measure.Startup(1, 1)]
        for size, cold, cached in [(0, good, good), (-1, good, good), (10, [None], good), (10, good, [])]:
            with self.assertRaises(ValueError):
                measure.report(size, {"cold": cold, "cached": cached}, "sim", "Xcode")

    @patch("measure.sys.stderr")
    @patch("measure.run_app")
    def test_cold_sample_cannot_be_reported_as_cached(self, run, stderr):
        run.return_value = subprocess.CompletedProcess([], 0, "PREBID_READY 3.5.0 cold 12 34 1000000000", "")
        self.assertIsNone(measure.launch("sim", "", "cached"))
        run.assert_called_once_with("sim", "CoreApp", "--cached")

    @patch("measure.sys.stderr")
    @patch("measure.LAUNCHES", 2)
    @patch("measure.run_app")
    def test_interleaves_cold_and_cached_processes(self, run, stderr):
        states = ["cold", "cached", "cold", "cached"]
        run.side_effect = [subprocess.CompletedProcess([], 0, "BASELINE_READY", "")] + [
            subprocess.CompletedProcess([], 0, f"PREBID_READY 3.5.0 {state} 10 30 1000000000", "")
            for state in states
        ]
        attempts = measure.measure_startup("sim", "")
        self.assertEqual([call.args[-1] for call in run.call_args_list[1:]], ["--" + s for s in states])
        self.assertEqual(len(attempts["cold"]), 2)
        self.assertEqual(len(attempts["cached"]), 2)

    @patch("first_bid.sys.stderr")
    def test_loopback_checks_both_user_agents_and_reports_timeouts_separately(self, stderr):
        outcomes = iter(["timeout", "ok", "ok", "ok"])

        def run_app(udid, app, cache, flag, port):
            self.assertEqual(flag, "--bid")
            for header, expected in [("ua", 204), ("wrong", 400)]:
                connection = http.client.HTTPConnection("127.0.0.1", int(port), timeout=5)
                connection.request("POST", "/openrtb2/auction", '{"device":{"ua":"ua"}}', {"User-Agent": header})
                self.assertEqual(connection.getresponse().status, expected)
                connection.close()
            marker = f"PREBID_BID {cache[2:]} {next(outcomes)} 1200000"
            return subprocess.CompletedProcess([], 0, marker, "")

        report = first_bid.measure_first_bid("sim", run_app, pairs=2)
        self.assertIn("| Cold | 1.20 ms | 1/2 |", report)
        self.assertIn("| Cached | 1.20 ms | 0/2 |", report)

    @patch("first_bid.sys.stderr")
    def test_all_cold_bids_timing_out_cannot_produce_a_latency(self, stderr):
        def run_app(udid, app, cache, flag, port):
            marker = "cold timeout 2000000000" if cache == "--cold" else "cached ok 12300000"
            return subprocess.CompletedProcess([], 0, f"PREBID_BID {marker}", "")

        report = first_bid.measure_first_bid("sim", run_app, pairs=1)
        self.assertIn("| Cold | No completed bids | 1/1 |", report)
        self.assertIn("| Cached | 12.30 ms | 0/1 |", report)
