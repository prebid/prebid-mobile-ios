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
        run.return_value = subprocess.CompletedProcess([], 0, "log\nPREBID_READY 3.5.0 1234567\napp: 42\n", "")
        self.assertEqual(measure.launch("sim", "3.5.0"), 1.234567)
        with self.assertRaisesRegex(ValueError, "does not match"):
            measure.launch("sim", "3.5.1")

    @patch("measure.sys.stderr")
    @patch("measure.subprocess.run")
    def test_missing_result_and_failed_exit_are_unsuccessful(self, run, stderr):
        run.side_effect = [
            subprocess.CompletedProcess([], 0, "app: 42\n", ""),
            subprocess.CompletedProcess([], 1, "PREBID_READY 3.5.0 1234567\n", ""),
        ]
        for _ in range(2):
            self.assertIsNone(measure.launch("sim", "3.5.0"))

    @patch("measure.subprocess.run")
    def test_simulator_timeout_invalidates_the_run(self, run):
        run.side_effect = subprocess.TimeoutExpired([], 180)
        with self.assertRaises(subprocess.TimeoutExpired):
            measure.launch("sim", "3.5.0")

    def test_failed_launch_counts_only_towards_stability(self):
        report = measure.report(2**20, [4, None, 2, 50, 1], "sim", "Xcode")
        self.assertIn("1.00 MiB (1,048,576 bytes)", report)
        self.assertIn("3.00 ms", report)
        self.assertIn("4/5 launches", report)

    def test_cannot_publish_empty_measurements(self):
        for size, samples in [(0, [1]), (-1, [1]), (10, [None]), (10, [])]:
            with self.assertRaises(ValueError):
                measure.report(size, samples, "sim", "Xcode")
