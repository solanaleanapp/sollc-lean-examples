"""Offline checks for the example data and the comparison tool."""

import hashlib
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import check


class MeasurementTests(unittest.TestCase):
    def test_pins_and_records(self):
        for pin, run in check.RUNS.items():
            with self.subTest(pin=pin):
                self.assertRegex(run["revision"], "^[0-9a-f]{40}$")
                self.assertEqual(run["revision"][:7], pin)
                for name in ("baseline", "proposal"):
                    self.assertGreater(run[name]["bytes"], 0)
                    self.assertRegex(run[name]["sha256"], "^[0-9a-f]{64}$")
                rows = check.recorded_rows(run)
                self.assertEqual(len(rows), 571)
                self.assertEqual(sum(ok for _, ok, *_ in rows), 563)
                self.assertEqual(sum(ok and net == 0 for _, ok, net, *_ in rows), 42)

    def test_missing_rows_and_changed_columns(self):
        rows = check.recorded_rows(check.RUNS[check.DEFAULT])
        check.compare_rows(rows, rows.copy())
        for changed in (rows[:-1], rows + rows[:1]):
            with self.assertRaisesRegex(ValueError, "rows"):
                check.compare_rows(rows, changed)
        for field, value in enumerate(("renamed-0", False, -1, 1, 1)):
            changed = list(rows[0])
            self.assertNotEqual(changed[field], value)
            changed[field] = value
            with self.assertRaisesRegex(ValueError, "mismatch"):
                check.compare_rows(rows, [tuple(changed), *rows[1:]])

    def test_malformed_or_reordered_rows(self):
        header = "case,success,net,cu_0,cu_1\n"
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "trace.csv"
            for contents in (
                "", "wrong header\n", header + "a-1,true,0,40,30\n",
                header + "a-0,maybe,0,40,30\n", header + "a-0,true,0,0,30\n",
                header + "a-0,true,0,40,-1\n", header + "a-0,true,0,40\n",
                header + "a-0,true,0,40,30\na-0,true,0,40,30\n",
            ):
                path.write_text(contents, encoding="utf-8")
                with self.subTest(contents=contents), self.assertRaises(ValueError):
                    check.load_rows(path)

    def test_csv_digest_and_cross_platform_line_endings(self):
        run = check.RUNS[check.DEFAULT]
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "trace.csv"
            raw = (check.ROOT / run["measurements"]).read_text(encoding="utf-8")
            alternate = dict(run, measurements=str(path.resolve()))
            path.write_bytes(raw.replace("\n", "\r\n").encode("utf-8"))
            self.assertEqual(check.recorded_rows(alternate), check.recorded_rows(run))
            path.write_bytes((raw + "\n").encode("utf-8"))
            with self.assertRaisesRegex(ValueError, "changed"):
                check.recorded_rows(alternate)

    def test_controls_preserve_identity_and_program_order(self):
        recorded = [("case-0", True, 1, 67, 60), ("case-1", False, 0, 22, 19)]
        controls = {
            "AA": [("case-0", True, 1, 67, 67), ("case-1", False, 0, 22, 22)],
            "BB": [("case-0", True, 1, 60, 60), ("case-1", False, 0, 19, 19)],
            "BA": [("case-0", True, 1, 60, 67), ("case-1", False, 0, 19, 22)],
        }
        for order, expected in controls.items():
            check.check_control(recorded, expected, order)
            for wrong in (recorded, expected[::-1]):
                with self.assertRaisesRegex(ValueError, "mismatch"):
                    check.check_control(recorded, wrong, order)

    def test_cli_rejects_wrong_programs_before_printing_totals(self):
        script = check.ROOT / "check.py"
        result = subprocess.run(
            [sys.executable, "-B", str(script), "--programs", str(script), str(script)],
            capture_output=True, text=True, check=False
        )
        self.assertEqual(result.returncode, 2)
        self.assertIn("SHA-256", result.stderr)
        self.assertNotIn("CU", result.stdout)

    def test_program_size_and_digest(self):
        good = b"example"
        expected = {"bytes": len(good), "sha256": hashlib.sha256(good).hexdigest()}
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "program.so"
            path.write_bytes(good)
            check.check_program(path, expected)
            for changed in (good[:-1], good + b"x", b"Example"):
                path.write_bytes(changed)
                with self.assertRaisesRegex(ValueError, "SHA-256"):
                    check.check_program(path, expected)


if __name__ == "__main__":
    unittest.main()
