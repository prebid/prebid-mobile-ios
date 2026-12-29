import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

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
            [], 0, "log\nPREBID_READY 3.5.0 1234567 2500000 1001000000\napp: 42\n", "")
        self.assertEqual(measure.launch("sim", "3.5.0"), (1.234567, 2.5))
        with self.assertRaisesRegex(ValueError, "does not match"):
            measure.launch("sim", "3.5.1")

    @patch("measure.sys.stderr")
    @patch("measure.subprocess.run")
    def test_missing_result_and_failed_exit_are_unsuccessful(self, run, stderr):
        run.side_effect = [
            subprocess.CompletedProcess([], 0, "app: 42\n", ""),
            subprocess.CompletedProcess([], 1, "PREBID_READY 3.5.0 1234567 2500000 1001000000\n", ""),
        ]
        for _ in range(2):
            self.assertIsNone(measure.launch("sim", "3.5.0"))

    @patch("measure.sys.stderr")
    @patch("measure.subprocess.run")
    def test_blocked_main_thread_is_unsuccessful(self, run, stderr):
        for response, successful in [(5_000_000_000, True), (5_000_000_001, False), (20_000_000_000, False)]:
            run.return_value = subprocess.CompletedProcess([], 0, f"PREBID_READY 3.5.0 1234567 0 {response}\n", "")
            self.assertEqual(measure.launch("sim", "3.5.0") is not None, successful)

    @patch("measure.subprocess.run")
    def test_simulator_timeout_invalidates_the_run(self, run):
        run.side_effect = subprocess.TimeoutExpired([], 180)
        with self.assertRaises(subprocess.TimeoutExpired):
            measure.launch("sim", "3.5.0")

    def test_failed_launch_counts_only_towards_stability(self):
        attempts = [measure.Startup(4, 40), None, measure.Startup(2, 20), measure.Startup(50, 60), measure.Startup(1, 10)]
        report = measure.report(2**20, attempts, "sim", "Xcode")
        self.assertIn("1.00 MiB (1,048,576 bytes)", report)
        self.assertRegex(report, r"Synchronous SDK startup .* 3\.00 ms")
        self.assertRegex(report, r"queued by SDK startup .* 30\.00 ms")
        self.assertIn("4/5 launches", report)

    def test_cannot_publish_empty_measurements(self):
        startup = measure.Startup(1, 1)
        for size, samples in [(0, [startup]), (-1, [startup]), (10, [None]), (10, [])]:
            with self.assertRaises(ValueError):
                measure.report(size, samples, "sim", "Xcode")
