"""Offline checks for the comparison tools. Run with python3 -m unittest."""

import json
from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from compare import PROGRAMS, compare
from generate import NAMES, generate

ROOT = Path(__file__).resolve().parent


class Checks(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.old, self.new = Path(temp.name, "a"), Path(temp.name, "b")
        self.data = b"\x7fELF" + bytes(range(100))
        for folder in self.old, self.new:
            folder.mkdir()
            for name in PROGRAMS:
                (folder / (name + ".so")).write_bytes(self.data)
        self.last = self.new / (PROGRAMS[-1] + ".so")

    def test_compares_every_byte(self):
        rows = compare(self.old, self.new)
        self.assertEqual([name for name, _, _ in rows], [p + ".so" for p in PROGRAMS])
        for _, size, digest in rows:
            self.assertEqual((size, digest), (len(self.data), sha256(self.data).hexdigest()))

    def test_last_byte_and_length_changes(self):
        for altered, pos in [(self.data[:-1]+b"x", 103), (self.data[:74], 74),
                             (self.data+b"x", 104)]:
            with self.subTest(pos=pos):
                self.last.write_bytes(altered)
                with self.assertRaisesRegex(ValueError, f"differs at byte {pos} "):
                    compare(self.old, self.new)

    def test_missing_file(self):
        self.last.unlink()
        with self.assertRaises(FileNotFoundError):
            compare(self.old, self.new)

    def test_same_output_directory(self):
        with self.assertRaisesRegex(ValueError, "independent"):
            compare(self.old, self.old)

    def test_empty_outputs(self):
        for folder in self.old, self.new:
            (folder / self.last.name).write_bytes(b"")
        with self.assertRaisesRegex(ValueError, "ELF header"):
            compare(self.old, self.new)

    def test_generator_requires_exact_base(self):
        with self.assertRaisesRegex(ValueError, "82b05a6"):
            generate(b"namespace LeanSVM.Verify.DslPubkeyQuery")

    def test_recorded_tools_and_entries(self):
        saved = json.loads((ROOT / "results.json").read_text(encoding="utf-8"))
        self.assertEqual(len(set(NAMES)), saved["comparedDefinitions"])
        self.assertEqual([p["entry"] for p in saved["programs"]], list(PROGRAMS))
        for path in ("generate.py", "compare.py", "Emit161.lean"):
            data = (ROOT / path).read_bytes().replace(b"\r\n", b"\n")
            self.assertEqual(sha256(data).hexdigest(), saved["tools"][path])


if __name__ == "__main__":
    unittest.main()
